import SwiftUI
import UIKit

// Director's "dark glass" look (December 9, 2026, owner request to bring the
// Steady redesign to Director): a near-black base with a soft colour glow,
// translucent glass cards on top, and the same pieces retuned for light mode.
// Ported from Steady's SteadyGlass with Director's palette: the icon blue is the
// accent, the glow is cobalt and teal by day and turns to sunset amber while the
// sun is in a golden-hour window. Tokens live in DirectorTheme (Theme.swift).

enum DirectorGlass {
    static let cardRadius: CGFloat = 28
    // Large enough that any glass shape becomes a capsule.
    static let pill: CGFloat = 999
}

// MARK: - Mood

// Day glow by default; golden while the sun at the screen's place is in a
// golden-hour window right now (−4° to 6°, the thresholds DayPlan and
// LightPhase use). Without a known place the mood stays day.
enum DirectorMood: Equatable {
    case day, golden

    init(latitude: Double?, longitude: Double?, now: Date = Date()) {
        guard let latitude, let longitude else {
            self = .day
            return
        }
        let elevation = Astro.sun(now, latitude: latitude, longitude: longitude).elevation
        self = LightPhase(elevation: elevation) == .golden ? .golden : .day
    }
}

private struct DirectorMoodKey: EnvironmentKey {
    static let defaultValue = DirectorMood.day
}

extension EnvironmentValues {
    var directorMood: DirectorMood {
        get { self[DirectorMoodKey.self] }
        set { self[DirectorMoodKey.self] = newValue }
    }
}

// MARK: - Backdrop

// Near-black base with a soft glow made of layered radial gradients (no live blur).
struct DirectorBackdrop: View {
    enum Intensity { case full, dim }

    var mood: DirectorMood
    var intensity: Intensity = .full
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.directorTheme) private var theme

    private struct Blob {
        let hex: UInt32
        let opacity: Double
        // Centre and radius measured on a 330 pt wide phone, as in Steady's design file.
        let x: CGFloat, y: CGFloat, radius: CGFloat
    }

    // Colours per mood and scheme, strongest blob first. Day: deep cobalt, teal, deep
    // blue and a small pale-cyan highlight, as dark as Steady's green so it glows, not glares. Golden: amber, orange, ember and a pale gold highlight.
    private var palette: [(hex: UInt32, opacity: Double)] {
        let dark = colorScheme == .dark
        switch mood {
        case .day:
            return dark
                ? [(0x1A4BB0, 1), (0x1592A8, 0.7), (0x0B2A6B, 0.9), (0x9FDCF5, 0.3)]
                : [(0x9DBCF5, 0.85), (0x9FDCE6, 0.7), (0xB3C6EC, 0.75), (0xDDF4FF, 0.6)]
        case .golden:
            return dark
                ? [(0xB4521A, 1), (0xE39A3D, 0.75), (0x7A2F14, 0.9), (0xFFD27A, 0.35)]
                : [(0xF6C39B, 0.85), (0xF8D9A6, 0.7), (0xEEB894, 0.7), (0xFFE9B0, 0.55)]
        }
    }

    private var blobs: [Blob] {
        let colors = palette
        switch intensity {
        case .full:
            return [
                Blob(hex: colors[0].hex, opacity: colors[0].opacity, x: 80, y: 110, radius: 170),
                Blob(hex: colors[1].hex, opacity: colors[1].opacity, x: 290, y: 250, radius: 130),
                Blob(hex: colors[2].hex, opacity: colors[2].opacity, x: 140, y: 370, radius: 120),
                Blob(hex: colors[3].hex, opacity: colors[3].opacity, x: 270, y: 30, radius: 100),
            ]
        case .dim:
            // Quieter: three blobs, mostly at the top, one low, at reduced strength.
            return [
                Blob(hex: colors[0].hex, opacity: colors[0].opacity * 0.8, x: 30, y: 40, radius: 150),
                Blob(hex: colors[1].hex, opacity: colors[1].opacity * 0.65, x: 320, y: 180, radius: 120),
                Blob(hex: colors[2].hex, opacity: colors[2].opacity * 0.8, x: 190, y: 706, radius: 130),
            ]
        }
    }

    private var fade: LinearGradient {
        let tint = theme.background
        let dark = colorScheme == .dark
        let stops: [Gradient.Stop]
        switch intensity {
        case .full:
            // The glow holds the top half and settles into the ground below it (near-black on dark).
            stops =
                dark
                ? [
                    .init(color: tint.opacity(0), location: 0), .init(color: tint.opacity(0.18), location: 0.4),
                    .init(color: tint.opacity(0.72), location: 0.62), .init(color: tint.opacity(0.96), location: 0.84),
                ]
                : [
                    .init(color: tint.opacity(0), location: 0), .init(color: tint.opacity(0.25), location: 0.45),
                    .init(color: tint.opacity(0.85), location: 1),
                ]
        case .dim:
            stops = [
                .init(color: tint.opacity(dark ? 0.05 : 0.10), location: 0),
                .init(color: tint.opacity(dark ? 0.45 : 0.60), location: 1),
            ]
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let height = max(geo.size.height, 1)
            // Keep the glow in proportion on wide screens (iPhone Duo, landscape, iPad).
            let scale = min(width, 520) / 330
            ZStack {
                theme.background
                ForEach(Array(blobs.enumerated()), id: \.offset) { _, blob in
                    let color = Color(hex: blob.hex)
                    // A blurred disc: solid core that falls off softly past its edge.
                    Rectangle().fill(
                        RadialGradient(
                            stops: [
                                .init(color: color.opacity(blob.opacity), location: 0),
                                .init(color: color.opacity(blob.opacity * 0.9), location: 0.5),
                                .init(color: color.opacity(blob.opacity * 0.4), location: 0.78),
                                .init(color: color.opacity(0), location: 1),
                            ],
                            center: UnitPoint(x: blob.x / 330, y: blob.y * scale / height),
                            startRadius: 0,
                            endRadius: (blob.radius + 80) * scale))
                }
                fade
            }
            .frame(width: width, height: height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DirectorScreenBackground: ViewModifier {
    @Environment(\.directorMood) private var environmentMood
    let intensity: DirectorBackdrop.Intensity
    let mood: DirectorMood?

    func body(content: Content) -> some View {
        content.background { DirectorBackdrop(mood: mood ?? environmentMood, intensity: intensity) }
    }
}

// MARK: - Glass

enum DirectorGlassTint { case none, accent }

private struct DirectorGlassModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: DirectorGlassTint
    @Environment(\.directorTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var dark: Bool { colorScheme == .dark }

    private var wash: LinearGradient {
        let colors: [Color]
        switch tint {
        case .none:
            colors =
                dark ? [.white.opacity(0.17), .white.opacity(0.06)] : [.white.opacity(0.62), .white.opacity(0.36)]
        case .accent:
            colors =
                dark
                ? [Color(hex: 0x7AA6FF).opacity(0.30), Color(hex: 0x7AA6FF).opacity(0.10)]
                : [Color(hex: 0x1F5FD6).opacity(0.14), Color(hex: 0x1F5FD6).opacity(0.05)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var border: Color {
        guard tint == .accent else { return theme.glassBorder }
        let high = contrast == .increased
        return dark
            ? Color(hex: 0x9DBFFF).opacity(high ? 0.8 : 0.45) : Color(hex: 0x1F5FD6).opacity(high ? 0.6 : 0.32)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    if reduceTransparency {
                        shape.fill(theme.surface)
                        if tint == .accent { shape.fill(theme.accent.opacity(dark ? 0.16 : 0.10)) }
                    } else {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(wash)
                    }
                }
                .shadow(color: .black.opacity(dark ? 0.28 : 0.07), radius: dark ? 17 : 12, y: dark ? 12 : 5)
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(border, lineWidth: 1)
                    if !reduceTransparency {
                        // Soft light catching the top edge.
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(dark ? 0.22 : 0.8), .white.opacity(0)], startPoint: .top,
                                endPoint: .center), lineWidth: 1)
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

// Fill for rows inside Forms and Lists drawn over the backdrop.
struct DirectorRowFill: View {
    @Environment(\.directorTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        if reduceTransparency { theme.surface } else { theme.rowFill }
    }
}

extension View {
    // Frosted glass: material, white wash, hairline border, top highlight and a soft shadow.
    func directorGlass(cornerRadius: CGFloat = DirectorGlass.cardRadius, tint: DirectorGlassTint = .none) -> some View {
        modifier(DirectorGlassModifier(cornerRadius: cornerRadius, tint: tint))
    }

    // Standard padded glass card used on scrolling screens.
    func directorCard(tint: DirectorGlassTint = .none) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .directorGlass(cornerRadius: DirectorGlass.cardRadius, tint: tint)
    }

    // Backdrop behind a whole screen. Mood defaults to the shared one.
    func directorScreenBackground(_ intensity: DirectorBackdrop.Intensity = .dim, mood: DirectorMood? = nil)
        -> some View
    {
        modifier(DirectorScreenBackground(intensity: intensity, mood: mood))
    }

    // For Forms and Lists: hide the system background and show the backdrop.
    func directorList(_ intensity: DirectorBackdrop.Intensity = .dim) -> some View {
        scrollContentBackground(.hidden).directorScreenBackground(intensity)
    }

    // Translucent row fill; apply to each Section (or loose row) of a Form or inset List.
    func directorRows() -> some View {
        listRowBackground(DirectorRowFill())
    }
}

// MARK: - Card pieces

// Uppercase, tracked card header with an optional trailing control.
struct DirectorCardHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.directorTheme) private var theme

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.caption.weight(.semibold))
                .tracking(1.3)
                .textCase(.uppercase)
                .foregroundStyle(theme.secondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing()
                .font(.footnote.weight(.semibold))
                // Keep a 44 pt touch target without making the header taller.
                .padding(.vertical, 11)
                .contentShape(Rectangle())
                .padding(.vertical, -11)
        }
        .frame(minHeight: 22)
    }
}

extension DirectorCardHeader where Trailing == EmptyView {
    init(title: LocalizedStringKey) { self.init(title: title) { EmptyView() } }
}

// 1 pt divider between rows in a glass card.
struct DirectorHairline: View {
    @Environment(\.directorTheme) private var theme
    var body: some View {
        Rectangle().fill(theme.line).frame(height: 1).accessibilityHidden(true)
    }
}

// MARK: - Buttons

// Solid, fully rounded primary button: white on dark, near-black navy on light.
struct DirectorSolidPillStyle: ButtonStyle {
    var compact = false
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        SolidPill(configuration: configuration, compact: compact, fullWidth: fullWidth)
    }

    private struct SolidPill: View {
        let configuration: ButtonStyleConfiguration
        let compact: Bool
        let fullWidth: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        // The light theme's text ink, so the pill reads as Director's navy-black.
        private let ink = Color(hex: 0x0E1A2E)

        var body: some View {
            let dark = colorScheme == .dark
            configuration.label
                .font(compact ? .subheadline.weight(.semibold) : .callout.weight(.semibold))
                .foregroundStyle(dark ? ink : .white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: compact ? 44 : 54)
                .background(
                    Capsule().fill(dark ? Color.white : ink)
                        .shadow(color: .black.opacity(dark ? 0.35 : 0.15), radius: dark ? 15 : 10, y: dark ? 10 : 5)
                )
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.4)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
        }
    }
}

// Glass, fully rounded secondary button.
struct DirectorGlassPillStyle: ButtonStyle {
    var compact = false
    var fullWidth = true
    var tint: DirectorGlassTint = .none

    func makeBody(configuration: Configuration) -> some View {
        GlassPill(configuration: configuration, compact: compact, fullWidth: fullWidth, tint: tint)
    }

    private struct GlassPill: View {
        let configuration: ButtonStyleConfiguration
        let compact: Bool
        let fullWidth: Bool
        let tint: DirectorGlassTint
        @Environment(\.directorTheme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(compact ? .subheadline.weight(.semibold) : .callout.weight(.semibold))
                .foregroundStyle(tint == .accent ? theme.accent : theme.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, compact ? 14 : 20).padding(.vertical, compact ? 6 : 10)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: compact ? 44 : 54)
                .directorGlass(cornerRadius: DirectorGlass.pill, tint: tint)
                .contentShape(Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
        }
    }
}

extension View {
    // Primary action: the solid pill, full width.
    func primaryAction() -> some View { buttonStyle(DirectorSolidPillStyle()) }
    // Secondary action: a compact glass pill sized to its label.
    func secondaryAction() -> some View { buttonStyle(DirectorGlassPillStyle(compact: true, fullWidth: false)) }
}

// MARK: - Hero

// Status colours for the hero's pill dot: amber in a golden hour, a cool
// daylight blue otherwise. Lifted on dark like Steady's mint and amber.
extension DirectorGlass {
    static let amber = Color.dynamic(light: 0xC27412, dark: 0xFFC46B)
    static let daylight = Color.dynamic(light: 0x1A7BC2, dark: 0x8FD3FF)
}

// The big centred number of a hero: the whole part at full weight and the rest
// (minutes, a unit) faded to 42%, at Steady's size and tracking.
struct DirectorHeroNumber: View {
    let whole: String
    let rest: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 76

    var body: some View {
        (Text(verbatim: whole) + Text(verbatim: rest).foregroundStyle(.primary.opacity(0.42)))
            .font(.system(size: size, weight: .semibold))
            .tracking(-size * 0.035)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

// A glass capsule with a glowing coloured dot and a short status.
struct DirectorStatusPill: View {
    let text: String
    let dot: Color

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(dot).frame(width: 8, height: 8).shadow(color: dot.opacity(0.9), radius: 5)
            Text(verbatim: text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .directorGlass(cornerRadius: DirectorGlass.pill)
    }
}

// The centred hero shared by Home, Sun & Moon, the paywall and onboarding:
// a small label, the big content, a status pill, then one or two quiet lines.
struct DirectorHero<Big: View, Pill: View>: View {
    let label: String
    var lines: [String] = []
    @ViewBuilder var big: () -> Big
    @ViewBuilder var pill: () -> Pill
    @Environment(\.directorTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.secondary)
                .multilineTextAlignment(.center)
            big().padding(.top, 4)
            pill().padding(.top, 12)
            if !lines.isEmpty {
                VStack(spacing: 5) {
                    ForEach(lines, id: \.self) { Text(verbatim: $0) }
                }
                .font(.footnote)
                .foregroundStyle(theme.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            }
        }
        .foregroundStyle(theme.text)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Glyphs and rows

// A thin monochrome glyph in a round glass badge, as at the start of Steady's rows.
struct DirectorBadge: View {
    let symbol: String
    var size: CGFloat = 40
    @Environment(\.directorTheme) private var theme

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(theme.text)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.primary.opacity(0.10)))
            .overlay(Circle().strokeBorder(theme.glassBorder, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

// The same round badge carrying a letter, for named items without a picture.
struct DirectorInitialBadge: View {
    let name: String
    @Environment(\.directorTheme) private var theme

    var body: some View {
        Text(verbatim: name.first.map { String($0).uppercased() } ?? "•")
            .font(.footnote.weight(.bold))
            .foregroundStyle(theme.text)
            .frame(width: 40, height: 40)
            .background(Circle().fill(Color.primary.opacity(0.10)))
            .overlay(Circle().strokeBorder(theme.glassBorder, lineWidth: 1))
            .accessibilityHidden(true)
    }
}

// A card row: title and optional subtitle on the leading side, a value and an
// optional chevron trailing. Rows in a card are split by DirectorHairline.
struct DirectorCardRow: View {
    let title: Text
    var subtitle: Text? = nil
    var value: Text? = nil
    var chevron = false
    @Environment(\.directorTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                title.font(.callout.weight(.semibold)).lineLimit(2)
                if let subtitle { subtitle.font(.footnote).foregroundStyle(theme.secondary) }
            }
            Spacer(minLength: 8)
            if let value {
                value.font(.callout.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            if chevron {
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.secondary).accessibilityHidden(true)
            }
        }
        .foregroundStyle(theme.text)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

// A small round glass button for a top row, 40 pt drawn inside a 44 pt target.
struct DirectorRoundButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { RoundButton(configuration: configuration) }

    private struct RoundButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.directorTheme) private var theme

        var body: some View {
            configuration.label
                .font(.headline.weight(.regular))
                .foregroundStyle(theme.text)
                .frame(width: 40, height: 40)
                .directorGlass(cornerRadius: 20)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
