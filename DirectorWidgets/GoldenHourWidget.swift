import SwiftUI
import WidgetKit

// The golden hour widget (kind "GoldenHour", unchanged since build 1): Home's hero
// countdown on glass, plus Lock Screen ring, line and inline versions.
struct GoldenHourWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GoldenHour", provider: LightProvider()) { entry in
            GoldenHourWidgetView(entry: entry)
                .widgetURL(DirectorDeepLink.sun.url)
        }
        .configurationDisplayName("Golden hour")
        .description("Today's golden hour, sunset and blue hour where you are.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct GoldenHourWidgetView: View {
    let entry: LightEntry
    @Environment(\.widgetFamily) private var family

    var body: some View { GoldenHourContent(entry: entry, family: family) }
}

// The golden hour layout for one family. The family is passed in (WidgetKit's
// environment value can only be read), so every family can also be drawn outside
// a widget host, as the render tests do.
struct GoldenHourContent: View {
    let entry: LightEntry
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        switch family {
        case .accessoryCircular:
            circular.containerBackground(for: .widget) { Color.clear }
        case .accessoryRectangular:
            rectangular.containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            inline.containerBackground(for: .widget) { Color.clear }
        case .systemMedium:
            medium.containerBackground(for: .widget) { WidgetStyle.background(golden: entry.isGolden) }
        default:
            small.containerBackground(for: .widget) { WidgetStyle.background(golden: entry.isGolden) }
        }
    }

    private var palette: GlassPalette { GlassPalette(renderingMode) }
    private var dot: Color { entry.isGolden ? WidgetStyle.amber : WidgetStyle.daylight }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            if entry.day == nil {
                header(String(localized: "Golden hour"))
                Spacer(minLength: 6)
                NeedsLocationView(palette: palette)
            } else if let light = entry.light {
                header(light.title)
                Spacer(minLength: 4)
                hero(light)
            } else {
                header(String(localized: "Golden hour"))
                Spacer(minLength: 4)
                Text("Today's light")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.primary)
                sunTimes.padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            small
            if let day = entry.day?.today {
                VStack(spacing: 6) {
                    timeChip(String(localized: "Sunrise"), "sunrise", day.sunrise)
                    timeChip(String(localized: "Golden hour"), "sun.horizon", day.goldenStart)
                    timeChip(String(localized: "Sunset"), "sunset", day.sunset)
                }
                .frame(width: 150)
            }
        }
    }

    // The dot and the hero's label, the full width so "Golden hour now" never truncates.
    private func header(_ title: String) -> some View {
        GlassTitle(title: Text(verbatim: title), dot: dot, palette: palette)
    }

    private func hero(_ light: HomeLight) -> some View {
        let count = HomeLight.countdown(from: entry.date, to: light.target)
        return VStack(alignment: .leading, spacing: 4) {
            GlassHeroNumber(whole: count.whole, rest: count.rest, size: 40, palette: palette)
            Text(verbatim: light.status)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(light.title) \(count.whole)\(count.rest). \(light.status)"))
    }

    private var sunTimes: some View {
        let day = entry.day?.today
        return Text(
            verbatim: [day?.sunrise, day?.sunset].compactMap { $0?.formatted(date: .omitted, time: .shortened) }
                .joined(separator: " · ")
        )
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(palette.secondary)
    }

    // The label scales down rather than truncating, so "Golden hour" (and longer French
    // labels) stay readable next to the time.
    private func timeChip(_ title: String, _ symbol: String, _ date: Date?) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .light))
                .foregroundStyle(palette.secondary)
                .frame(width: 14)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Spacer(minLength: 2)
            Text(verbatim: date?.formatted(date: .omitted, time: .shortened) ?? "—")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: .infinity)
        .glassDroplet(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Lock Screen

    private var circular: some View {
        Group {
            if let light = entry.light, let day = entry.day {
                let count = HomeLight.countdown(from: entry.date, to: light.target)
                Gauge(value: day.progress(at: entry.date, to: light.target)) {
                    Image(systemName: "sun.horizon")
                } currentValueLabel: {
                    VStack(spacing: -1) {
                        Image(systemName: symbol(light.kind)).font(.system(size: 10, weight: .medium))
                        Text(verbatim: count.whole + count.rest.trimmingCharacters(in: .whitespaces))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                    }
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
                .accessibilityLabel(Text(verbatim: "\(light.title) \(count.whole)\(count.rest)"))
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: entry.day == nil ? "location.slash" : "sun.horizon")
                        .font(.system(size: 18, weight: .light))
                }
                .accessibilityLabel(
                    entry.day == nil ? Text("Open Director to allow location") : Text("Today's light"))
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let light = entry.light, let day = entry.day {
                let count = HomeLight.countdown(from: entry.date, to: light.target)
                Label {
                    Text(verbatim: light.title)
                } icon: {
                    Image(systemName: symbol(light.kind))
                }
                .font(.system(size: 13, weight: .semibold))
                .widgetAccentable()
                (Text(verbatim: count.whole) + Text(verbatim: count.rest).foregroundStyle(.secondary))
                    .font(.system(size: 22, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Gauge(value: day.progress(at: entry.date, to: light.target)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .accessibilityHidden(true)
            } else {
                Label(
                    entry.day == nil ? "Open Director to allow location" : "Today's light",
                    systemImage: entry.day == nil ? "location.slash" : "sun.horizon"
                )
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var inline: some View {
        Group {
            if let light = entry.light {
                let count = HomeLight.countdown(from: entry.date, to: light.target)
                Label {
                    Text(verbatim: "\(light.title) \(count.whole)\(count.rest)")
                } icon: {
                    Image(systemName: symbol(light.kind))
                }
            } else if entry.day == nil {
                // Short enough for the line above the clock, which truncates the longer prompt.
                Label("Allow location", systemImage: "location.slash")
            } else {
                Label("Today's light", systemImage: "sun.horizon")
            }
        }
    }

    private func symbol(_ kind: HomeLight.Kind) -> String {
        switch kind {
        case .sunriseIn: "sunrise"
        case .goldenNow, .goldenIn: "sun.horizon"
        case .blueNow: "moon.stars"
        }
    }
}
