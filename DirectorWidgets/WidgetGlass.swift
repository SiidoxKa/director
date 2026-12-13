import SwiftUI
import WidgetKit

// Liquid glass for Director's widgets (build 17), the construction Steady's widgets
// use: a near-black container with a soft colour glow, static glass "droplets"
// (soft white fill, a rim bright at the top-leading edge, an inner top highlight),
// white type with faded secondary text, and thin glyphs. The glow is the app's:
// cobalt and teal by day, amber while a golden hour is on. SwiftUI's glassEffect
// is not used: the system already draws its own glass in the clear Home Screen mode.

enum WidgetStyle {
    // The app's golden-hour window: sun between −4° and 6° (LightPhase's thresholds).
    static func isGolden(elevation: Double?) -> Bool {
        guard let elevation else { return false }
        return elevation >= -4 && elevation < 6
    }

    // Near-black base with layered radial glows, darker towards the bottom so white
    // text keeps its contrast.
    static func background(golden: Bool) -> some View {
        let glow: (UInt32, UInt32, UInt32) = golden ? (0xB4521A, 0xE39A3D, 0xFFD27A) : (0x1A4BB0, 0x1592A8, 0x9FDCF5)
        return ZStack {
            Color(hex: 0x05070B)
            RadialGradient(
                colors: [Color(hex: glow.0).opacity(0.95), .clear], center: UnitPoint(x: 0.15, y: 0.05),
                startRadius: 0, endRadius: 190)
            RadialGradient(
                colors: [Color(hex: glow.1).opacity(0.55), .clear], center: UnitPoint(x: 0.95, y: 0.45),
                startRadius: 0, endRadius: 150)
            RadialGradient(
                colors: [Color(hex: glow.2).opacity(0.22), .clear], center: UnitPoint(x: 0.85, y: 0),
                startRadius: 0, endRadius: 110)
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.05), location: 0), .init(color: .black.opacity(0.25), location: 0.45),
                    .init(color: .black.opacity(0.62), location: 1),
                ], startPoint: .top, endPoint: .bottom)
        }
    }

    // Status colours, the app's dark-mode values: amber in a golden hour, daylight blue otherwise.
    static let amber = Color(hex: 0xFFC46B)
    static let daylight = Color(hex: 0x8FD3FF)
    static let moonlight = Color(hex: 0xDCE6F5)
    // Dark ink on a white or tinted fill.
    static let ink = Color(hex: 0x0B0E13)
    static let secondaryWhite = Color.white.opacity(0.65)
}

// A small glass droplet. In the tinted and clear Home Screen modes the fill is
// dropped and only a plain rim stays, so content keeps its contrast.
struct GlassDroplet<S: InsettableShape>: ViewModifier {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let shape: S
    var fillOpacity: Double = 0.12

    func body(content: Content) -> some View {
        if renderingMode == .fullColor {
            content.background {
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [.white.opacity(fillOpacity + 0.06), .white.opacity(max(0, fillOpacity - 0.04))],
                            startPoint: .top, endPoint: .bottom))
                    shape.inset(by: 1.5)
                        .stroke(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.32), location: 0),
                                    .init(color: .white.opacity(0), location: 0.3),
                                ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.55), .white.opacity(0.08)], startPoint: .topLeading,
                            endPoint: .bottomTrailing), lineWidth: 1)
                }
            }
        } else {
            content.background { shape.strokeBorder(Color.primary.opacity(0.35), lineWidth: 1) }
        }
    }
}

extension View {
    func glassDroplet<S: InsettableShape>(_ shape: S, fillOpacity: Double = 0.12) -> some View {
        modifier(GlassDroplet(shape: shape, fillOpacity: fillOpacity))
    }
}

// Colours that follow the Home Screen rendering mode: white on the dark glow in
// full colour, `.primary` / `.secondary` when the system tints or clears the widget.
struct GlassPalette {
    let fullColor: Bool
    init(_ mode: WidgetRenderingMode) { fullColor = mode == .fullColor }
    var primary: Color { fullColor ? .white : .primary }
    var secondary: Color { fullColor ? WidgetStyle.secondaryWhite : .secondary }
    var faint: Color { fullColor ? .white.opacity(0.15) : .primary.opacity(0.2) }
    func tone(_ color: Color) -> Color { fullColor ? color : .primary }
}

// "● Golden hour in": a glowing dot and a title at the top of a widget.
struct GlassTitle: View {
    let title: Text
    var dot: Color
    let palette: GlassPalette

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(palette.tone(dot))
                .frame(width: 7, height: 7)
                .shadow(color: palette.fullColor ? dot.opacity(0.8) : .clear, radius: 3)
                .widgetAccentable()
                .accessibilityHidden(true)
            title
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// The app hero's number: the whole part at full weight, the unit or minutes faded.
struct GlassHeroNumber: View {
    let whole: String
    let rest: String
    var size: CGFloat = 40
    let palette: GlassPalette

    var body: some View {
        (Text(verbatim: whole).foregroundStyle(palette.primary)
            + Text(verbatim: rest).foregroundStyle(palette.primary.opacity(0.42)))
            .font(.system(size: size, weight: .semibold))
            .tracking(-0.035 * size)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .widgetAccentable()
    }
}

// Shown when the widget has no location reading yet.
struct NeedsLocationView: View {
    let palette: GlassPalette
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "location.slash")
                .font(.system(size: compact ? 15 : 20, weight: .light))
                .foregroundStyle(palette.secondary)
                .accessibilityHidden(true)
            Text("Open Director to allow location")
                .font(.system(size: compact ? 12 : 13, weight: .medium))
                .foregroundStyle(palette.primary)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
