import SwiftUI

// Dark glass palette (December 9, 2026, owner request: apply the Steady app's
// redesign to Director). This replaces the earlier flat, gradient-free rule.
// Dark is a near-black ground with a faint blue cast under a soft colour glow
// (DirectorGlass.swift); light is a cool pale ground. Cards are translucent
// glass with a hairline border, and Form/List rows use a translucent fill; the
// opaque surface is the fallback under Reduce Transparency. Secondary ink, the
// hairline and borders strengthen under Increase Contrast. The icon blue stays
// the one accent. Icons are thin monochrome glyphs in the ink colour, bare or in
// round glass badges. The navy field family is unchanged: the viewfinder still
// draws on it. The widgets have their own glass (DirectorWidgets/WidgetGlass.swift).
struct DirectorTheme {
    // Ground: behind the glow and under every screen.
    var background: Color { .dynamic(light: 0xEEF2F7, dark: 0x05070B) }
    // Opaque card colour, used when Reduce Transparency is on.
    var surface: Color { .dynamic(light: 0xFFFFFF, dark: 0x12161D) }
    var raised: Color { .dynamic(light: 0xFFFFFF, dark: 0x1B212B) }
    // Ink: text and the strongest marks.
    var text: Color { .dynamic(light: 0x0E1A2E, dark: 0xF2F2F2) }
    var secondary: Color {
        .dynamic(light: 0x0E1A2E, dark: 0xFFFFFF, lightAlpha: 0.66, darkAlpha: 0.68, lightHigh: 0.84, darkHigh: 0.86)
    }
    // Hairline: separators and dividers on glass.
    var line: Color {
        .dynamic(light: 0x0E1A2E, dark: 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.12, lightHigh: 0.24, darkHigh: 0.32)
    }
    // Border around glass cards and pills.
    var glassBorder: Color {
        .dynamic(light: 0x0E1A2E, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.20, lightHigh: 0.30, darkHigh: 0.48)
    }
    // Translucent fill for Form and List rows over the backdrop.
    var rowFill: Color {
        .dynamic(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.70, darkAlpha: 0.08, lightHigh: 0.90, darkHigh: 0.14)
    }
    // The one accent: the icon's blue, lifted for contrast on dark.
    var accent: Color { .dynamic(light: 0x1F5FD6, dark: 0x7AA6FF) }
    var accentInk: Color { .dynamic(light: 0xFFFFFF, dark: 0x0B0E13) }
    // A flat navy colour field with its own inks: the viewfinder's waiting card.
    var field: Color { .dynamic(light: 0x0E1A2E, dark: 0x111A2C) }
    var fieldSurface: Color { .dynamic(light: 0x1B2940, dark: 0x1E2840) }
    var fieldInk: Color { .dynamic(light: 0xF3F1EC, dark: 0xF2F2F2) }
    var fieldMuted: Color { .dynamic(light: 0xA7B0BF, dark: 0x98989F) }
    var cyan: Color { accent }
    // A translucent tint inside glass cards: fields, tiles and tracks.
    var wash: Color {
        .dynamic(light: 0x0E1A2E, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.10, lightHigh: 0.12, darkHigh: 0.18)
    }
    var mark: Color { fieldInk }
    var ink: Color { accentInk }
}

private struct DirectorThemeKey: EnvironmentKey {
    static let defaultValue = DirectorTheme()
}

extension EnvironmentValues {
    var directorTheme: DirectorTheme {
        get { self[DirectorThemeKey.self] }
        set { self[DirectorThemeKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
    // Light/dark colour with optional alpha, and a stronger alpha under Increase Contrast.
    static func dynamic(
        light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1, lightHigh: CGFloat? = nil,
        darkHigh: CGFloat? = nil
    ) -> Color {
        Color(
            uiColor: UIColor { traits in
                let isDark = traits.userInterfaceStyle == .dark
                let high = traits.accessibilityContrast == .high
                let hex = isDark ? dark : light
                let alpha =
                    isDark ? (high ? darkHigh ?? darkAlpha : darkAlpha) : (high ? lightHigh ?? lightAlpha : lightAlpha)
                return UIColor(
                    red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                    blue: CGFloat(hex & 255) / 255, alpha: alpha)
            })
    }
}
