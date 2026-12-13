import UIKit

// What a director:// link asks for: a tool to open (the widgets' links), or a camera
// kit someone shared to add (a scanned kit QR code). Anything else is ignored.
enum IncomingLink: Equatable {
    case tool(DirectorDeepLink)
    case kit(CameraKit)

    init?(url: URL) {
        if let link = DirectorDeepLink(url: url) {
            self = .tool(link)
        } else if let kit = CameraKitLink.kit(from: url) {
            self = .kit(kit)
        } else {
            return nil
        }
    }
}

// Asks "Add camera kit?" over whatever is on screen: Home, an open tool, Settings or
// any other sheet. Until build 17 the question was a SwiftUI alert on Home. While a tool
// or a sheet was presented from Home, SwiftUI could not show that alert: it closed the
// tool instead, the alert never appeared and its state stayed set, so every later kit
// link was ignored until Director restarted. A UIKit alert on the topmost screen needs
// no SwiftUI presentation state, so nothing on screen is closed and nothing gets stuck.
@MainActor
final class KitImportPrompt {
    static let shared = KitImportPrompt()

    private weak var alert: UIAlertController?
    private var pending: CameraKit?
    private var waiting: Task<Void, Never>?

    var isShowing: Bool { alert?.presentingViewController != nil }

    // Shows the question for the newest kit; a kit question already on screen is replaced.
    func offer(_ kit: CameraKit, language: String) {
        pending = kit
        waiting?.cancel()
        guard let alert, alert.presentingViewController != nil else {
            presentWhenReady(language: language)
            return
        }
        alert.dismiss(animated: false) { [weak self] in
            MainActor.assumeIsolated { self?.presentWhenReady(language: language) }
        }
    }

    // A tool link arrived: the kit question goes away, as Cancel would, before the tool opens.
    func withdraw(then action: @escaping @MainActor () -> Void) {
        pending = nil
        waiting?.cancel()
        guard let alert, alert.presentingViewController != nil else {
            action()
            return
        }
        alert.dismiss(animated: false) { MainActor.assumeIsolated { action() } }
    }

    // A screen that is still sliding in or out cannot present yet: try again shortly,
    // for up to about ten seconds.
    private func presentWhenReady(language: String) {
        waiting = Task { [weak self] in
            for _ in 0..<60 {
                guard let self, !Task.isCancelled else { return }
                if self.pending == nil || self.present(language: language) { return }
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            }
        }
    }

    private func present(language: String) -> Bool {
        guard let kit = pending, let top = Self.topScreen(), !top.isBeingPresented, !top.isBeingDismissed,
            !(top is UIAlertController)
        else { return false }
        let text = { (key: String) in AppText.get(key, language: language) }
        let alert = UIAlertController(title: text("Add camera kit?"), message: kit.name, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: text("Cancel"), style: .cancel))
        alert.addAction(
            UIAlertAction(title: text("Add"), style: .default) { _ in
                MainActor.assumeIsolated {
                    CameraKitStore.shared.importKit(kit)
                    Haptics.success()
                }
            })
        pending = nil
        self.alert = alert
        top.present(alert, animated: true)
        return true
    }

    // The screen on top of Director's own window (not the lock cover above it).
    static func topScreen() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard let window = scene?.windows.first(where: { $0.windowLevel == .normal && !$0.isHidden }) else {
            return nil
        }
        var top = window.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
