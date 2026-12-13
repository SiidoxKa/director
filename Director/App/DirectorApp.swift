import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

@main
@MainActor
struct DirectorApp: App {
    @UIApplicationDelegateAdaptor(DirectorAppDelegate.self) private var appDelegate
    @StateObject private var entitlement = EntitlementManager()
    private let persistence = Result { try Persistence.makeContainer() }

    var body: some Scene {
        WindowGroup {
            switch persistence {
            case .success(let container):
                AppHost(container: container)
                    .environmentObject(entitlement)
                    .modelContainer(container)
            case .failure:
                ContentUnavailableView(
                    "Local storage unavailable", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text(
                        "Your saved data has not been replaced. Restart the app and check available device storage.")
                )
                .preferredColorScheme(.dark)
            }
        }
    }
}

// Whether first-run onboarding covers the app. UI tests skip it unless a test asks for it.
enum OnboardingGate {
    static func isShowing(onboardingComplete: Bool) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-director-onboarding-test")
            || (!onboardingComplete && !arguments.contains("-director-ui-testing"))
    }
}

private struct AppHost: View {
    // The oldest saved project or location, so existing users count their days from it.
    // Read once, only while no first-use date is saved yet.
    private func earliestWork() -> Date? {
        guard UserDefaults.standard.object(forKey: ReviewGate.firstUseKey) == nil else { return nil }
        let projects = (try? context.fetch(FetchDescriptor<ScoutProject>()))?.map(\.createdAt) ?? []
        let locations = (try? context.fetch(FetchDescriptor<ScoutLocation>()))?.map(\.createdAt) ?? []
        return (projects + locations).min()
    }

    @AppStorage("director.onboardingComplete") private var onboardingComplete = false
    @AppStorage(DirectorAppearance.key) private var appearance = "system"
    @StateObject private var store: DirectorStore
    @StateObject private var lock = AppLock()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var entitlement: EntitlementManager

    init(container: ModelContainer) {
        _store = StateObject(wrappedValue: DirectorStore(context: container.mainContext))
    }

    // With the lock on, the cover also shows whenever Director is not on screen, so the
    // app switcher picture shows nothing. It only locks (asks again) after the background.
    private func lockCoverVisible(_ phase: ScenePhase) -> Bool {
        lock.isLocked || (lock.isEnabled && phase != .active)
    }

    private func updateLockCover(_ phase: ScenePhase) {
        AppLockCover.shared.update(
            visible: lockCoverVisible(phase), lock: lock, store: store, appearance: appearance)
    }

    var body: some View {
        Group {
            if store.profile != nil {
                RootView()
            } else {
                ContentUnavailableView(
                    "Settings unavailable", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Restart the app to try opening your settings again."))
            }
        }
        // Drawn in the app's own window too, so nothing shows before the cover window is up.
        .overlay {
            if lockCoverVisible(scenePhase) { AppLockView(interactive: false).accessibilityHidden(true) }
        }
        .directorAppearance()
        .environmentObject(store)
        .environmentObject(lock)
        .fullScreenCover(
            isPresented: Binding(
                get: { OnboardingGate.isShowing(onboardingComplete: onboardingComplete) },
                set: { if !$0 { onboardingComplete = true } })
        ) {
            OnboardingView { onboardingComplete = true }.directorAppearance().environmentObject(store)
        }
        .onAppear {
            AppearanceApplier.apply(appearance)
            updateLockCover(scenePhase)
            if scenePhase == .active { Task { await lock.unlockAutomaticallyIfNeeded() } }
        }
        .onChange(of: appearance) { _, stored in
            AppearanceApplier.apply(stored)
            updateLockCover(scenePhase)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                lock.lock()
            case .active:
                AppearanceApplier.apply(appearance)
                // The widgets read their own location; once the app is open (and may just have
                // been allowed location), let them leave their "open Director" state.
                WidgetCenter.shared.reloadAllTimelines()
                lock.refreshMethod()
                Task { await lock.unlockAutomaticallyIfNeeded() }
            default: break
            }
            updateLockCover(phase)
        }
        .onChange(of: lock.isLocked) { _, _ in updateLockCover(scenePhase) }
        .onChange(of: lock.isEnabled) { _, _ in updateLockCover(scenePhase) }
        .task { ReviewPrompt.recordFirstUse(earliestWork: earliestWork()) }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            // Recheck expiration while foregrounded, even when StoreKit sends no update.
            while !Task.isCancelled {
                await entitlement.refreshAccess()
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
            }
        }
        .alert(
            "Could not save",
            isPresented: Binding(
                get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })
        ) {
            Button("OK") { store.saveError = nil }
        } message: {
            Text("The change was not saved. Check available storage and try again.")
        }
    }
}
