import LocalAuthentication
import SwiftUI
import UIKit

// "Lock with Face ID" (build 17), ported from Steady's AppLock. Off unless the user
// turns it on in Settings > Privacy & lock. iOS checks Face ID, Touch ID or the
// passcode; Director only learns whether the check passed and never sees face data.
// The setting is saved on this iPhone only (UserDefaults), like the appearance choice.

// How this iPhone can confirm its owner. Only used for wording.
enum AppLockMethod: Equatable {
    case faceID, touchID, passcode

    // "Lock with Face ID", "Lock with Passcode".
    var toggleTitle: String {
        switch self {
        case .faceID: String(localized: "Lock with Face ID")
        case .touchID: String(localized: "Lock with Touch ID")
        case .passcode: String(localized: "Lock with Passcode")
        }
    }
    var unlockTitle: String {
        switch self {
        case .faceID: String(localized: "Unlock with Face ID")
        case .touchID: String(localized: "Unlock with Touch ID")
        case .passcode: String(localized: "Unlock with Passcode")
        }
    }
    var symbol: String {
        switch self {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .passcode: "lock"
        }
    }
}

enum AppLockResult: Equatable {
    case success
    // Wrong face or finger, or the user cancelled.
    case failed
    // iOS stopped the check, for example because the app left the screen. Try again when active.
    case interrupted
    // The iPhone can't check its owner, for example because the passcode was removed.
    case unavailable
}

// Wraps LocalAuthentication so tests never call LAContext.
@MainActor
protocol AppLockAuthenticating {
    // nil when the iPhone has no passcode, so nothing can be checked.
    func availableMethod() -> AppLockMethod?
    func authenticate(reason: String) async -> AppLockResult
}

// Face ID or Touch ID, with the device passcode as fallback (`.deviceOwnerAuthentication`).
struct SystemAppLockAuthenticator: AppLockAuthenticating {
    func availableMethod() -> AppLockMethod? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return nil }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .passcode
        }
    }

    func authenticate(reason: String) async -> AppLockResult {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return .unavailable }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
                ? .success : .failed
        } catch let error as LAError {
            switch error.code {
            case .passcodeNotSet: return .unavailable
            case .systemCancel, .appCancel, .notInteractive: return .interrupted
            default: return .failed
            }
        } catch {
            return .failed
        }
    }
}

// Lock state for the whole app. The views only read it; every rule lives here so it can be tested.
@MainActor
final class AppLock: ObservableObject {
    static let storageKey = "director.appLock.v1"

    @Published private(set) var isEnabled: Bool
    // True while the lock screen must stay up until the owner is confirmed.
    @Published private(set) var isLocked: Bool
    @Published private(set) var isAuthenticating = false
    // nil when the iPhone has no passcode.
    @Published private(set) var method: AppLockMethod?
    // A widget or camera kit link that arrived while locked. Opened after unlocking.
    @Published private(set) var pendingLink: URL?

    private let defaults: UserDefaults
    private let authenticator: AppLockAuthenticating
    // The lock screen asks once by itself each time it locks. After that, the button asks again.
    private var didPromptAutomatically = false

    // Unit and UI test runs never lock, so they can't trigger a Face ID prompt.
    static var isTestRun: Bool {
        let process = ProcessInfo.processInfo
        return process.environment["XCTestConfigurationFilePath"] != nil
            || process.arguments.contains("-director-ui-testing")
    }

    init(defaults: UserDefaults = .standard, authenticator: AppLockAuthenticating = SystemAppLockAuthenticator()) {
        self.defaults = defaults
        self.authenticator = authenticator
        let enabled = defaults.bool(forKey: Self.storageKey) && !(defaults === UserDefaults.standard && Self.isTestRun)
        isEnabled = enabled
        // Locked from launch when the setting is on.
        isLocked = enabled
        method = authenticator.availableMethod()
    }

    // Re-reads Face ID, Touch ID or passcode, for the setting's title.
    func refreshMethod() {
        method = authenticator.availableMethod()
    }

    // Turning the lock on needs a successful check first. Returns whether it is on.
    @discardableResult func enable() async -> Bool {
        guard !isEnabled else { return true }
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        let result = await authenticator.authenticate(
            reason: String(localized: "Confirm it’s you to turn on the lock for Director."))
        isAuthenticating = false
        refreshMethod()
        guard result == .success else { return false }
        isEnabled = true
        defaults.set(true, forKey: Self.storageKey)
        return true
    }

    // Turning it off needs no check: the app is already unlocked when the setting is visible.
    func disable() {
        isEnabled = false
        isLocked = false
        defaults.set(false, forKey: Self.storageKey)
    }

    // Called when the app goes to the background. Not on `.inactive`: the Face ID sheet itself
    // makes the app inactive, and locking then would ask again and again.
    func lock() {
        guard isEnabled else { return }
        // Coming back from the background asks once by itself again, even after a cancelled check.
        didPromptAutomatically = false
        isLocked = true
    }

    // Asks once by itself after locking, when the app is on screen.
    func unlockAutomaticallyIfNeeded() async {
        guard isLocked, !didPromptAutomatically, !isAuthenticating else { return }
        didPromptAutomatically = true
        await unlock()
    }

    // The lock screen's button. Asks for Face ID, Touch ID or the passcode.
    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        let result = await authenticator.authenticate(reason: String(localized: "Unlock Director."))
        isAuthenticating = false
        switch result {
        case .success:
            isLocked = false
        case .unavailable:
            // The passcode was removed after the lock was turned on. Never lock someone out of
            // their own work: open the app and leave the setting as it is. Settings then
            // explains that a passcode is needed.
            isLocked = false
        case .interrupted:
            // iOS stopped the check (for example the app left the screen). Ask again next time.
            didPromptAutomatically = false
        case .failed:
            break
        }
        refreshMethod()
    }

    // A link to open now, or nil when it is kept until the app is unlocked.
    // Only the newest link is kept.
    func receive(_ link: URL) -> URL? {
        guard isLocked else { return link }
        pendingLink = link
        return nil
    }

    // The kept link, once unlocked. Returns it only once.
    func takePendingLink() -> URL? {
        guard !isLocked, let link = pendingLink else { return nil }
        pendingLink = nil
        return link
    }
}

// MARK: - Lock screen

// Covers everything while locked, on the glass hero grammar: a tracked caption, a
// glass lock badge, a title and the solid pill at the bottom. Always the day glow.
struct AppLockView: View {
    @EnvironmentObject private var lock: AppLock
    @Environment(\.directorTheme) private var theme
    // The copy drawn inside the main window has no button: the cover window above it handles input.
    var interactive = true

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 18) {
                Text(verbatim: "DIRECTOR")
                    .font(.caption.weight(.bold))
                    .tracking(3)
                    .foregroundStyle(theme.secondary)
                    .accessibilityHidden(true)
                Image(systemName: "lock")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(theme.text)
                    .frame(width: 84, height: 84)
                    .directorGlass(cornerRadius: 42)
                    .accessibilityHidden(true)
                Text("Director is locked")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(theme.text)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 24)
            Spacer()
            if interactive {
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label((lock.method ?? .passcode).unlockTitle, systemImage: (lock.method ?? .passcode).symbol)
                }
                .buttonStyle(DirectorSolidPillStyle())
                .disabled(lock.isAuthenticating)
                .accessibilityIdentifier("lock.unlock")
                .padding(.horizontal, 26)
                .padding(.bottom, 24)
                .frame(maxWidth: 520)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { DirectorBackdrop(mood: .day, intensity: .full).ignoresSafeArea() }
    }
}

// A separate window above the app's own window, so the lock also covers open sheets
// and full-screen covers (the viewfinder, onboarding) and the picture iOS takes for
// the app switcher.
@MainActor
final class AppLockCover {
    static let shared = AppLockCover()
    private var window: UIWindow?

    func update(visible: Bool, lock: AppLock, store: DirectorStore, appearance: String) {
        if visible { show(lock: lock, store: store, appearance: appearance) } else { hide() }
    }

    private func show(lock: AppLock, store: DirectorStore, appearance: String) {
        let style = DirectorAppearance.interfaceStyle(for: appearance)
        // Close the keyboard: iOS draws it above every app window, so it would stay up over the
        // cover, also in the app switcher picture.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if let window {
            window.overrideUserInterfaceStyle = style
            window.isHidden = false
            return
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState != .unattached }) ?? scenes.first else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = style
        let host = UIHostingController(
            rootView: AppLockView().directorAppearance().environmentObject(lock).environmentObject(store))
        host.view.backgroundColor = UIColor(DirectorTheme().background)
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }

    private func hide() {
        window?.isHidden = true
        window = nil
    }
}
