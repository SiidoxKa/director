import SwiftUI
import WidgetKit

// MARK: - Light dial (small)

// The day as a half dial from sunrise (left) to sunset (right), with both golden
// windows marked in amber, the sun's place on it, and the next event in the middle.
struct LightDialWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LightDial", provider: LightProvider()) { entry in
            LightDialView(entry: entry)
                .widgetURL(DirectorDeepLink.sun.url)
        }
        .configurationDisplayName("Light dial")
        .description("Where the sun is in today's light, with the golden hours marked.")
        .supportedFamilies([.systemSmall])
    }
}

struct LightDialView: View {
    let entry: LightEntry
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var palette: GlassPalette { GlassPalette(renderingMode) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GlassTitle(
                title: Text("Light"), dot: entry.isGolden ? WidgetStyle.amber : WidgetStyle.daylight, palette: palette)
            Spacer(minLength: 4)
            if let day = entry.day {
                dial(day).frame(maxWidth: .infinity)
            } else {
                NeedsLocationView(palette: palette, compact: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { WidgetStyle.background(golden: entry.isGolden) }
    }

    private func dial(_ day: LightDay) -> some View {
        let today = day.today
        let light = day.light(at: entry.date)
        return VStack(spacing: 4) {
            DayDial(
                sun: fraction(entry.date, today),
                morningGolden: window(today.sunrise, today.morningGoldenEnd, today),
                eveningGolden: window(today.goldenStart, today.sunset, today),
                isUp: (entry.elevation ?? -1) > -0.833,
                palette: palette
            )
            .overlay(alignment: .bottom) {
                if let light {
                    let count = HomeLight.countdown(from: entry.date, to: light.target)
                    GlassHeroNumber(whole: count.whole, rest: count.rest, size: 24, palette: palette)
                        .padding(.horizontal, 22)
                }
            }
            Text(verbatim: light?.status ?? String(localized: "Today's light"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityText(light)))
    }

    private func accessibilityText(_ light: HomeLight?) -> String {
        guard let light else { return String(localized: "Today's light") }
        let count = HomeLight.countdown(from: entry.date, to: light.target)
        return "\(light.title) \(count.whole)\(count.rest). \(light.status)"
    }

    // Place of a moment between sunrise and sunset, 0...1; nil without both.
    private func fraction(_ date: Date?, _ day: GoldenHourDay) -> Double? {
        guard let date, let rise = day.sunrise, let set = day.sunset, set > rise else { return nil }
        return min(1, max(0, date.timeIntervalSince(rise) / set.timeIntervalSince(rise)))
    }

    private func window(_ start: Date?, _ end: Date?, _ day: GoldenHourDay) -> ClosedRange<Double>? {
        guard let from = fraction(start, day), let to = fraction(end, day), to > from else { return nil }
        return from...to
    }
}

// A half circle open at the bottom. Fractions run left to right over the top.
struct DayDial: View {
    let sun: Double?
    let morningGolden: ClosedRange<Double>?
    let eveningGolden: ClosedRange<Double>?
    let isUp: Bool
    let palette: GlassPalette
    var diameter: CGFloat = 118
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            arc(0...1).stroke(palette.faint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            ForEach([morningGolden, eveningGolden].compactMap { $0 }, id: \.lowerBound) { range in
                arc(range)
                    .stroke(palette.tone(WidgetStyle.amber), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .widgetAccentable()
            }
            if let sun {
                Circle()
                    .fill(palette.primary.opacity(isUp ? 1 : 0.45))
                    .frame(width: lineWidth + 6, height: lineWidth + 6)
                    .shadow(color: palette.fullColor && isUp ? .white.opacity(0.6) : .clear, radius: 4)
                    .offset(knobOffset(sun))
            }
        }
        .frame(width: diameter, height: diameter)
        .frame(width: diameter, height: diameter / 2 + lineWidth, alignment: .top)
        .accessibilityHidden(true)
    }

    private func arc(_ range: ClosedRange<Double>) -> some Shape {
        Circle().trim(from: 0.5 + 0.5 * range.lowerBound, to: 0.5 + 0.5 * range.upperBound)
    }

    private func knobOffset(_ value: Double) -> CGSize {
        let angle = Angle.degrees(180 + 180 * value).radians
        let radius = diameter / 2
        return CGSize(width: radius * cos(angle), height: radius * sin(angle))
    }
}

// MARK: - Light today (medium)

// Today's four moments as glass rows; the next one is tinted.
struct LightTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LightToday", provider: LightProvider()) { entry in
            LightTodayView(entry: entry)
                .widgetURL(DirectorDeepLink.sun.url)
        }
        .configurationDisplayName("Light today")
        .description("Sunrise, golden hour, sunset and the end of blue hour, with the next one marked.")
        .supportedFamilies([.systemMedium])
    }
}

struct LightTodayView: View {
    let entry: LightEntry
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var palette: GlassPalette { GlassPalette(renderingMode) }
    private var tint: Color { entry.isGolden ? WidgetStyle.amber : WidgetStyle.daylight }

    private struct Moment: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let date: Date?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                GlassTitle(title: Text("Light today"), dot: tint, palette: palette)
                Spacer(minLength: 4)
                Text(entry.date, format: .dateTime.weekday(.abbreviated).day())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.5)
                    .textCase(.uppercase)
                    .foregroundStyle(palette.secondary)
            }
            if let day = entry.day {
                let moments = moments(day.today)
                let next = moments.first { ($0.date ?? .distantPast) > entry.date }?.id
                VStack(spacing: 4) {
                    ForEach(moments) { row($0, isNext: $0.id == next) }
                }
            } else {
                Spacer(minLength: 0)
                NeedsLocationView(palette: palette)
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { WidgetStyle.background(golden: entry.isGolden) }
    }

    private func moments(_ day: GoldenHourDay) -> [Moment] {
        [
            Moment(id: "sunrise", title: String(localized: "Sunrise"), symbol: "sunrise", date: day.sunrise),
            Moment(id: "golden", title: String(localized: "Golden hour"), symbol: "sun.horizon", date: day.goldenStart),
            Moment(id: "sunset", title: String(localized: "Sunset"), symbol: "sunset", date: day.sunset),
            Moment(id: "blue", title: String(localized: "Blue hour ends"), symbol: "moon.stars", date: day.blueEnd),
        ]
    }

    private func row(_ moment: Moment, isNext: Bool) -> some View {
        let past = (moment.date ?? .distantFuture) <= entry.date
        return HStack(spacing: 8) {
            Image(systemName: moment.symbol)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(isNext ? palette.tone(tint) : palette.secondary)
                .frame(width: 20, height: 18)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                    shape.fill(isNext && palette.fullColor ? tint.opacity(0.22) : .clear)
                        .overlay {
                            shape.strokeBorder(isNext ? palette.tone(tint).opacity(0.6) : palette.faint, lineWidth: 1)
                        }
                }
                .widgetAccentable(isNext)
                .accessibilityHidden(true)
            Text(verbatim: moment.title)
                .font(.system(size: 12, weight: isNext ? .semibold : .medium))
                .foregroundStyle(past ? palette.secondary : palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            if isNext {
                Text("Next")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1)
                    .textCase(.uppercase)
                    .foregroundStyle(palette.tone(tint))
                    .widgetAccentable()
            }
            Text(verbatim: moment.date?.formatted(date: .omitted, time: .shortened) ?? "—")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isNext ? palette.tone(tint) : past ? palette.secondary : palette.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 22, maxHeight: .infinity)
        .glassDroplet(RoundedRectangle(cornerRadius: 10, style: .continuous), fillOpacity: isNext ? 0.22 : 0.08)
        .accessibilityElement(children: .combine)
    }
}
