import Foundation

#if canImport(ActivityKit)
    import ActivityKit
#endif

// Today's light events for one place, shared by the app, the widget and the Live
// Activity. Times come from the local NOAA day plan; nothing is fetched.
struct GoldenHourDay: Sendable, Equatable {
    let sunrise: Date?
    let morningGoldenEnd: Date?
    let goldenStart: Date?
    let sunset: Date?
    let blueEnd: Date?

    init(sunrise: Date?, morningGoldenEnd: Date?, goldenStart: Date?, sunset: Date?, blueEnd: Date?) {
        self.sunrise = sunrise
        self.morningGoldenEnd = morningGoldenEnd
        self.goldenStart = goldenStart
        self.sunset = sunset
        self.blueEnd = blueEnd
    }

    init(date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) {
        let plan = DayPlan(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
        func event(_ name: String) -> Date? { plan.sunEvents.first { $0.name == name }?.date }
        self.init(
            sunrise: event("Sunrise"), morningGoldenEnd: event("Morning golden hour ends"),
            goldenStart: event("Evening golden hour begins"), sunset: event("Sunset"),
            blueEnd: event("Evening golden hour ends / blue hour begins"))
    }

    enum Phase: Equatable, Sendable {
        case beforeGolden(Date)  // counting down to the evening golden hour
        case golden(until: Date)  // golden hour now, until sunset
        case blue(until: Date)  // after sunset, blue hour until it ends
        case done  // today's evening light is over, or there is none (polar day/night)
    }

    func phase(at now: Date) -> Phase {
        if let start = goldenStart, now < start { return .beforeGolden(start) }
        if let sunset, now < sunset { return .golden(until: sunset) }
        if let blueEnd, now < blueEnd { return .blue(until: blueEnd) }
        return .done
    }

    // Moments the widget should redraw: each boundary still ahead today.
    func refreshDates(after now: Date) -> [Date] {
        [goldenStart, sunset, blueEnd].compactMap { $0 }.filter { $0 > now }.sorted()
    }
}

#if canImport(ActivityKit)
    // A countdown on the Lock Screen and Dynamic Island for one evening's light.
    struct GoldenHourAttributes: ActivityAttributes {
        struct ContentState: Codable, Hashable {
            var goldenStart: Date
            var sunset: Date
            var blueEnd: Date?
        }
        var place: String
    }
#endif
