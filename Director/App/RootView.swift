import StoreKit
import SwiftUI

enum DirectorTab: String, CaseIterable, Identifiable {
    case viewfinder, sun, scout
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .viewfinder: "Viewfinder"
        case .sun: "Sun & Moon"
        case .scout: "Scout"
        }
    }
    var symbol: String {
        switch self {
        case .viewfinder: "viewfinder"
        case .sun: "sun.horizon"
        case .scout: "mappin.and.ellipse"
        }
    }
    var detail: LocalizedStringKey {
        switch self {
        case .viewfinder: "Choose your camera. Find your lens."
        case .sun: "Plan the light for your next shot."
        case .scout: "Keep every location in one place."
        }
    }
}

// A deep link's destination, handed to the open tool so it can switch to it.
struct ToolRequest: Equatable {
    let id = UUID()
    let tool: DirectorTab
    let newLocation: Bool
}

struct RootView: View {
    @State private var selected: DirectorTab?
    @State private var settings = false
    @Namespace private var zoom
    @State private var toolRequest: ToolRequest?
    @AppStorage("director.openViewfinderAfterOnboarding") private var openViewfinder = false
    @AppStorage("director.onboardingComplete") private var onboardingComplete = false
    @EnvironmentObject private var lock: AppLock
    @EnvironmentObject private var store: DirectorStore
    @ObservedObject private var review = ReviewPrompt.shared
    @Environment(\.requestReview) private var requestReview
    // A link that arrived during first-run onboarding; opened once it is done.
    @State private var linkAfterOnboarding: URL?
    var body: some View {
        HomeView(
            isCovered: selected != nil, zoom: zoom,
            openTool: { tool in
                Haptics.tap()
                toolRequest = nil
                selected = tool
            }, openSettings: { settings = true }
        )
        .accessibilityHidden(selected != nil)
        .onAppear { DirectorAppDelegate.setCameraActive(false) }
        // First run: go straight into the viewfinder framed for the chosen camera.
        .onChange(of: openViewfinder, initial: true) { _, open in
            guard open else { return }
            openViewfinder = false
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                selected = .viewfinder
            }
        }
        .sheet(isPresented: $settings) { SettingsView().directorAppearance() }
        // A scanned kit QR code opens director://kit; ask before adding it, over whatever is
        // on screen. Widget links (director://sun and the rest) open a tool, as tapping it on
        // Home would. While locked the link waits, and opens once Director is unlocked.
        .onOpenURL { url in
            if let now = lock.receive(url) { handle(now) }
        }
        .onChange(of: lock.isLocked) { _, _ in
            if let url = lock.takePendingLink() { handle(url) }
        }
        // A good moment for the rating prompt waits until no sheet, paywall or viewfinder is up.
        .task(id: review.pending) {
            while review.pending != nil, !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
                review.askIfPending(
                    isBusy: ReviewPrompt.screenIsBusy(toolOpen: selected != nil, locked: lock.isLocked),
                    requestReview: requestReview)
            }
        }
        .onChange(of: onboardingComplete) { _, done in
            guard done, let url = linkAfterOnboarding else { return }
            linkAfterOnboarding = nil
            Task {
                // Let onboarding's cover finish closing first.
                try? await Task.sleep(for: .milliseconds(700))
                handle(url)
            }
        }
        .fullScreenCover(
            item: $selected,
            onDismiss: {
                toolRequest = nil
                DirectorAppDelegate.setCameraActive(false)
            }
        ) { tool in
            // The tool grows out of its Home card instead of sliding up.
            DirectorToolView(initialTool: tool, request: toolRequest).directorAppearance()
                .navigationTransition(.zoom(sourceID: tool, in: zoom))
        }
    }

    private func handle(_ url: URL) {
        // Onboarding covers the app: keep the link until it is done.
        if OnboardingGate.isShowing(onboardingComplete: onboardingComplete) {
            linkAfterOnboarding = url
            return
        }
        switch IncomingLink(url: url) {
        case .tool(let link): KitImportPrompt.shared.withdraw { open(link) }
        case .kit(let kit): KitImportPrompt.shared.offer(kit, language: store.locale.identifier)
        case nil: break
        }
    }

    private func open(_ link: DirectorDeepLink) {
        let tool: DirectorTab =
            switch link {
            case .viewfinder: .viewfinder
            case .sun: .sun
            case .scout, .newLocation: .scout
            }
        toolRequest = ToolRequest(tool: tool, newLocation: link == .newLocation)
        guard selected == nil else { return }  // the open tool switches itself
        // A full-screen cover can't appear while Settings is still sliding away.
        let closingSettings = settings
        settings = false
        Task {
            if closingSettings { try? await Task.sleep(for: .milliseconds(500)) }
            selected = tool
        }
    }
}

private struct DirectorToolView: View {
    // Seed the initial selection once; the camera menu can then switch tools.
    let initialTool: DirectorTab
    let request: ToolRequest?
    @State private var current: DirectorTab?
    @State private var settings = false
    @State private var paywall = false
    @State private var handledRequest: UUID?
    @State private var newLocationRequest: UUID?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.directorTheme) private var theme
    private var tool: DirectorTab { current ?? initialTool }
    var body: some View {
        NavigationStack {
            Group {
                switch tool {
                case .viewfinder:
                    ViewfinderView(
                        openPro: { paywall = true }, openSettings: { settings = true },
                        selectModule: { current = $0 }, goHome: { dismiss() })
                case .sun: SunView(openPro: { paywall = true })
                case .scout: ScoutView(openPro: { paywall = true }, newLocationRequest: newLocationRequest)
                }
            }
            .navigationTitle(tool.title).navigationBarTitleDisplayMode(.large)
            .toolbar(tool == .viewfinder ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Home", systemImage: "house")
                    }
                    .tint(theme.text)
                    .accessibilityIdentifier("tool-home")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        settings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }.accessibilityLabel("Settings").accessibilityIdentifier("settings")
                }
            }
        }
        .monospacedDigit().foregroundStyle(theme.text)
        .statusBarHidden(tool == .viewfinder)
        .onChange(of: tool) { _, value in DirectorAppDelegate.setCameraActive(value == .viewfinder) }
        // A widget link while a tool is open: go to its tool, as the camera menu would.
        .onChange(of: request, initial: true) { _, request in
            guard let request, request.id != handledRequest else { return }
            handledRequest = request.id
            settings = false
            paywall = false
            current = request.tool
            if request.newLocation { newLocationRequest = request.id }
        }
        .sheet(isPresented: $settings) { SettingsView().directorAppearance() }
        .sheet(isPresented: $paywall) { PaywallView().directorAppearance() }
    }
}
