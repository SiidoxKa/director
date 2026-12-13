import UIKit

// Home and planning tools are portrait. The director's viewfinder is landscape
// only (owner decision, October 25, 2026): requesting a landscape-only mask turns
// the interface sideways even if the phone is held upright or rotation is locked.
// Use the supported scene API, never UIDevice KVC orientation tricks.
@MainActor
final class DirectorAppDelegate: NSObject, UIApplicationDelegate {
    static var orientationMask: UIInterfaceOrientationMask = .portrait
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }
    static func setCameraActive(_ active: Bool) {
        orientationMask = active ? .landscape : .portrait
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            guard scene.activationState == .foregroundActive else { continue }
            for window in scene.windows {
                var controller = window.rootViewController
                controller?.setNeedsUpdateOfSupportedInterfaceOrientations()
                while let presented = controller?.presentedViewController {
                    presented.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = presented
                }
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask))
        }
    }
}
