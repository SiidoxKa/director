import SwiftUI
import WeatherKit

// The 10-day forecast from WeatherKit, laid out like the Weather app: day,
// condition, rain chance, and each day's low-to-high range on a shared scale
// so warm and cool days read at a glance. The shoot day is highlighted.
struct DailyForecastList: View {
    let days: [DayWeather]
    let imperial: Bool
    var highlight: Date? = nil
    var timeZone: TimeZone = .current
    @Environment(\.directorTheme) private var theme
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }
    private var range: ClosedRange<Double> {
        let lows = days.map { value($0.lowTemperature) }
        let highs = days.map { value($0.highTemperature) }
        let low = lows.min() ?? 0
        let high = max(highs.max() ?? 1, low + 1)
        return low...high
    }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.date) { index, day in
                let selected = highlight.map { calendar.isDate($0, inSameDayAs: day.date) } ?? false
                HStack(spacing: 10) {
                    Text(verbatim: dayName(day.date, index: index)).font(.subheadline.weight(.semibold))
                        .frame(width: 58, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    VStack(spacing: 0) {
                        Image(systemName: day.symbolName).symbolRenderingMode(.hierarchical).font(
                            .title3.weight(.light))
                        if day.precipitationChance >= 0.1 {
                            Text(verbatim: "\(Int((day.precipitationChance * 100).rounded()))%")
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Color(hex: 0x3A9BFF))
                        }
                    }.frame(width: 36)
                    Text(verbatim: degrees(day.lowTemperature)).font(.subheadline).foregroundStyle(theme.secondary)
                        .monospacedDigit().frame(width: 38, alignment: .trailing)
                    RangeBar(
                        low: value(day.lowTemperature), high: value(day.highTemperature), scale: range,
                        track: theme.wash)
                    Text(verbatim: degrees(day.highTemperature)).font(.subheadline.weight(.semibold))
                        .monospacedDigit().frame(width: 38, alignment: .leading)
                }
                .padding(.horizontal, 8).frame(minHeight: 44)
                .background(
                    selected ? theme.accent.opacity(0.12) : .clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    Text(verbatim: "\(dayName(day.date, index: index)), \(day.condition.description)")
                        + Text(verbatim: ", \(degrees(day.lowTemperature)) – \(degrees(day.highTemperature))"))
                if index < days.count - 1 { Divider().overlay(theme.line).padding(.leading, 8) }
            }
        }
    }
    private func value(_ t: Measurement<UnitTemperature>) -> Double {
        t.converted(to: imperial ? .fahrenheit : .celsius).value
    }
    private func degrees(_ t: Measurement<UnitTemperature>) -> String { "\(Int(value(t).rounded()))°" }
    private func dayName(_ date: Date, index: Int) -> String {
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        return date.formatted(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated))
    }
}

// A day's temperature range on the week's scale, cool blue to warm orange.
private struct RangeBar: View {
    let low: Double
    let high: Double
    let scale: ClosedRange<Double>
    let track: Color
    var body: some View {
        GeometryReader { g in
            let span = scale.upperBound - scale.lowerBound
            let start = (low - scale.lowerBound) / span * g.size.width
            let end = (high - scale.lowerBound) / span * g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x5AC8FA), Color(hex: 0xFFC53D), Color(hex: 0xFF8A3D)],
                            startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(width: max(6, end - start)).offset(x: start)
            }
        }.frame(height: 5).accessibilityHidden(true)
    }
}

// A compact week strip for Home: day, condition and high/low.
struct WeekStrip: View {
    let days: [DayWeather]
    let imperial: Bool
    @Environment(\.directorTheme) private var theme
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(days.prefix(10).enumerated()), id: \.element.date) { index, day in
                    VStack(spacing: 6) {
                        Text(
                            verbatim: index == 0
                                ? String(localized: "Today") : day.date.formatted(.dateTime.weekday(.abbreviated))
                        ).font(.caption.weight(.semibold)).foregroundStyle(theme.secondary)
                        Image(systemName: day.symbolName).symbolRenderingMode(.hierarchical).font(
                            .title3.weight(.light)
                        )
                        .frame(height: 24)
                        Text(verbatim: degrees(day.highTemperature)).font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text(verbatim: degrees(day.lowTemperature)).font(.caption).foregroundStyle(theme.secondary)
                            .monospacedDigit()
                    }
                    .frame(width: 58).padding(.vertical, 10)
                    .background(theme.wash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }.scrollClipDisabled()
    }
    private func degrees(_ t: Measurement<UnitTemperature>) -> String {
        "\(Int(t.converted(to: imperial ? .fahrenheit : .celsius).value.rounded()))°"
    }
}
