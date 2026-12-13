import CoreLocation
import WidgetKit

// One place's light around an entry's moment: yesterday's end of light, today's
// events and tomorrow's sunrise, all from the local NOAA day plan.
struct LightDay: Sendable {
    let today: GoldenHourDay
    let tomorrowSunrise: Date?
    // Every boundary from yesterday's blue hour end to tomorrow's sunrise, in order.
    let boundaries: [Date]

    init(today: GoldenHourDay, yesterday: GoldenHourDay?, tomorrow: GoldenHourDay?) {
        self.today = today
        tomorrowSunrise = tomorrow?.sunrise
        let todays = [today.sunrise, today.morningGoldenEnd, today.goldenStart, today.sunset, today.blueEnd]
        boundaries = ([yesterday?.blueEnd ?? yesterday?.sunset] + todays + [tomorrow?.sunrise]).compactMap { $0 }
            .sorted()
    }

    func light(at now: Date) -> HomeLight? { HomeLight(now: now, today: today, tomorrowSunrise: tomorrowSunrise) }

    // How far the countdown has come since the previous boundary, 0...1, for the Lock Screen ring.
    func progress(at now: Date, to target: Date) -> Double {
        let start = boundaries.last { $0 <= now } ?? target.addingTimeInterval(-12 * 3600)
        let span = target.timeIntervalSince(start)
        guard span > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / span))
    }
}

struct LightEntry: TimelineEntry {
    let date: Date
    // nil without a location reading: the widget asks the user to open Director.
    let day: LightDay?
    let elevation: Double?

    var light: HomeLight? { day?.light(at: date) }
    var isGolden: Bool { WidgetStyle.isGolden(elevation: elevation) }

    static func sample(_ now: Date = Date()) -> LightEntry {
        let today = GoldenHourDay(
            sunrise: now.addingTimeInterval(-30_000), morningGoldenEnd: now.addingTimeInterval(-27_000),
            goldenStart: now.addingTimeInterval(5_880), sunset: now.addingTimeInterval(8_280),
            blueEnd: now.addingTimeInterval(9_900))
        return LightEntry(
            date: now, day: LightDay(today: today, yesterday: nil, tomorrow: nil), elevation: 21)
    }
}

// Builds the light from the widget's own location reading. Widgets share the app's
// location permission when the user allows "While Using the App or Widgets";
// nothing is fetched and no data comes from the app.
struct LightProvider: TimelineProvider {
    func placeholder(in context: Context) -> LightEntry { .sample() }

    func getSnapshot(in context: Context, completion: @escaping (LightEntry) -> Void) {
        if context.isPreview {
            completion(.sample())
        } else {
            completion(Self.entries(now: Date(), location: CLLocationManager().location).first ?? .sample())
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LightEntry>) -> Void) {
        let now = Date()
        let entries = Self.entries(now: now, location: CLLocationManager().location)
        let reload = entries.count > 1 ? now.addingTimeInterval(Self.minuteSpan) : now.addingTimeInterval(3600)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }

    // Countdowns read in whole minutes, so the next two hours get an entry each
    // minute, plus one at each light boundary so the widget flips on time. The
    // timeline then reloads.
    static let minuteSpan: TimeInterval = 2 * 3600

    static func entries(now: Date, location: CLLocation?, calendar: Calendar = .current) -> [LightEntry] {
        guard let location else { return [LightEntry(date: now, day: nil, elevation: nil)] }
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        var days: [Date: GoldenHourDay] = [:]
        func day(_ date: Date) -> GoldenHourDay {
            let key = calendar.startOfDay(for: date)
            if let cached = days[key] { return cached }
            let made = GoldenHourDay(
                date: key.addingTimeInterval(12 * 3600), latitude: lat, longitude: lon, timeZone: .current)
            days[key] = made
            return made
        }
        func entry(_ date: Date) -> LightEntry {
            let light = LightDay(
                today: day(date), yesterday: day(date.addingTimeInterval(-86_400)),
                tomorrow: day(date.addingTimeInterval(86_400)))
            return LightEntry(
                date: date, day: light, elevation: Astro.sun(date, latitude: lat, longitude: lon).elevation)
        }
        let firstMinute = calendar.dateInterval(of: .minute, for: now).map { $0.end } ?? now.addingTimeInterval(60)
        var dates = [now]
        var minute = firstMinute
        while minute < now.addingTimeInterval(minuteSpan) {
            dates.append(minute)
            minute = minute.addingTimeInterval(60)
        }
        let end = now.addingTimeInterval(minuteSpan)
        let boundaries = Set(
            [now, end.addingTimeInterval(-1)].flatMap { entry($0).day?.boundaries ?? [] }
                .filter { $0 > now && $0 < end })
        dates.append(contentsOf: boundaries)
        return dates.sorted().map(entry)
    }
}
