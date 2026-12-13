import SwiftUI
import UIKit

struct DirectorAppearance: ViewModifier {
    static let key = "director.appearance"
    @EnvironmentObject private var store: DirectorStore
    @AppStorage(DirectorAppearance.key) private var appearance = "system"
    // Settings' Dark mode switch stores "dark" or "light". "system" means the switch
    // was never used (or an earlier build's System choice); like Steady, those people
    // get Dark, the glass look's home. The legacy nightMode flag only mirrors the switch.
    static func colorScheme(for stored: String) -> ColorScheme { stored == "light" ? .light : .dark }
    static func interfaceStyle(for stored: String) -> UIUserInterfaceStyle { stored == "light" ? .light : .dark }
    func body(content: Content) -> some View {
        let theme = DirectorTheme()
        content
            .environment(\.directorTheme, theme)
            .environment(\.locale, store.locale)
            .environment(
                \.layoutDirection,
                store.locale.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
            )
            // Presented sheets have their own hosting surface: apply here as well as at root.
            .preferredColorScheme(Self.colorScheme(for: appearance))
            .tint(theme.accent)
    }
}

extension View {
    func directorAppearance() -> some View { modifier(DirectorAppearance()) }
}

// `.preferredColorScheme` alone does not always repaint the window on a physical
// iPhone (Steady found the switch doing nothing there), so the style is also set
// on every window of every connected scene: at launch, when the choice changes and
// when the app returns to the foreground.
@MainActor
enum AppearanceApplier {
    static func apply(_ stored: String) {
        let style = DirectorAppearance.interfaceStyle(for: stored)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
