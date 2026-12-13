import CoreLocation
import SwiftUI
import WidgetKit

// Tonight's moon: the phase drawn as a shape, its name and how much is lit,
// from the app's own lunar math (Moon.swift). It needs no location; with one,
// the drawing follows the hemisphere and the glow follows the sun.
struct MoonEntry: TimelineEntry {
    let date: Date
    let fraction: Double
    let illumination: Double
    let southern: Bool
    let golden: Bool

    init(date: Date, location: CLLocation?) {
        self.date = date
        let phase = Lunar.phase(date)
        fraction = phase.fraction
        illumination = phase.illumination
        southern = (location?.coordinate.latitude ?? 0) < 0
        golden =
            location.map {
                WidgetStyle.isGolden(
                    elevation: Astro.sun(date, latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                        .elevation)
            } ?? false
    }
}

struct MoonProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoonEntry { MoonEntry(date: Date(), location: nil) }

    func getSnapshot(in context: Context, completion: @escaping (MoonEntry) -> Void) {
        completion(MoonEntry(date: Date(), location: context.isPreview ? nil : CLLocationManager().location))
    }

    // The phase moves slowly: an entry every 30 minutes for six hours.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoonEntry>) -> Void) {
        let now = Date()
        let location = CLLocationManager().location
        let entries = (0..<12).map { MoonEntry(date: now.addingTimeInterval(Double($0) * 1800), location: location) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(6 * 3600))))
    }
}

struct MoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Moon", provider: MoonProvider()) { entry in
            MoonWidgetView(entry: entry)
                .widgetURL(DirectorDeepLink.sun.url)
        }
        .configurationDisplayName("Moon")
        .description("Tonight's moon phase and how much of it is lit.")
        .supportedFamilies([.systemSmall])
    }
}

struct MoonWidgetView: View {
    let entry: MoonEntry
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var palette: GlassPalette { GlassPalette(renderingMode) }
    private var name: String { String(localized: String.LocalizationValue(Lunar.phaseName(entry.fraction))) }
    private var percent: Int { Int((entry.illumination * 100).rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                GlassTitle(title: Text("Moon"), dot: WidgetStyle.moonlight, palette: palette)
                Spacer(minLength: 4)
                MoonDisc(fraction: entry.fraction, southern: entry.southern, palette: palette)
                    .frame(width: 58, height: 58)
            }
            Spacer(minLength: 4)
            GlassHeroNumber(whole: "\(percent)", rest: "%", size: 34, palette: palette)
            Text(verbatim: name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text("Illuminated")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.5)
                .textCase(.uppercase)
                .foregroundStyle(palette.secondary)
                .padding(.top, 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Moon: \(name), \(percent)% illuminated"))
        .containerBackground(for: .widget) { WidgetStyle.background(golden: entry.golden) }
    }
}

// The moon as a glass disc with its lit part drawn on top.
struct MoonDisc: View {
    let fraction: Double
    let southern: Bool
    let palette: GlassPalette

    var body: some View {
        ZStack {
            Circle().fill(palette.faint)
            MoonLitShape(fraction: fraction)
                .fill(palette.fullColor ? AnyShapeStyle(WidgetStyle.moonlight) : AnyShapeStyle(Color.primary))
                .shadow(color: palette.fullColor ? .white.opacity(0.35) : .clear, radius: 6)
                .scaleEffect(x: southern ? -1 : 1)
                .widgetAccentable()
            Circle().strokeBorder(palette.primary.opacity(0.3), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

// The sunlit part of the disc for an age fraction (0 new, 0.5 full), as seen from
// the northern hemisphere: lit from the right while waxing, from the left while waning.
// The terminator is a half ellipse whose width follows cos(2π·fraction).
struct MoonLitShape: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let waxing = fraction < 0.5
        let squeeze = cos(2 * .pi * fraction)
        let steps = 48
        var path = Path()
        // The lit limb, top to bottom, then the terminator back up.
        for step in 0...steps {
            let y = -1 + 2 * Double(step) / Double(steps)
            let width = (1 - y * y).squareRoot()
            let x = waxing ? width : -width
            let point = CGPoint(x: center.x + radius * x, y: center.y + radius * y)
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        for step in stride(from: steps, through: 0, by: -1) {
            let y = -1 + 2 * Double(step) / Double(steps)
            let width = (1 - y * y).squareRoot()
            let x = (waxing ? squeeze : -squeeze) * width
            path.addLine(to: CGPoint(x: center.x + radius * x, y: center.y + radius * y))
        }
        path.closeSubpath()
        return path
    }
}
