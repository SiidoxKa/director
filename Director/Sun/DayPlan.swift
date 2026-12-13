import Foundation

struct LightEvent: Identifiable, Sendable {
    let name: String
    let date: Date
    var id: String { name + String(date.timeIntervalSince1970) }
}
struct DayPlan: Sendable {
    let start: Date
    let end: Date
    let latitude: Double
    let longitude: Double
    let sunEvents: [LightEvent]
    let moonEvents: [LightEvent]
    let noon: Date
    init(date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        start = cal.startOfDay(for: date)
        end = cal.date(byAdding: .day, value: 1, to: start)!
        self.latitude = latitude
        self.longitude = longitude
        var solar: [LightEvent] = []
        var lunar: [LightEvent] = []
        let thresholds: [(Double, String, String)] = [
            (-18, "Astronomical dawn", "Astronomical dusk"), (-12, "Nautical dawn", "Nautical dusk"),
            (-6, "Civil dawn / blue hour begins", "Civil dusk / blue hour ends"),
            (-4, "Morning blue hour ends / golden hour begins", "Evening golden hour ends / blue hour begins"),
            (-0.833, "Sunrise", "Sunset"), (6, "Morning golden hour ends", "Evening golden hour begins"),
        ]
        for (alt, rise, set) in thresholds {
            for (time, up) in Self.crossings(
                start: start, end: end, threshold: alt,
                position: { Astro.sun($0, latitude: latitude, longitude: longitude).elevation })
            {
                solar.append(LightEvent(name: up ? rise : set, date: time))
            }
        }
        for (time, up) in Self.crossings(
            start: start, end: end, threshold: -0.833,
            position: { Lunar.position($0, latitude: latitude, longitude: longitude).elevation })
        {
            lunar.append(LightEvent(name: up ? "Moonrise" : "Moonset", date: time))
        }
        sunEvents = solar.sorted { $0.date < $1.date }
        moonEvents = lunar.sorted { $0.date < $1.date }
        // Solar noon is meridian transit (true solar time = 720 minutes), not the
        // maximum elevation: seasonal declination drift moves the latter at the poles.
        // Iterate NOAA equation of time at the transit instant, checking adjacent UTC
        // dates because the chosen civil day may use another zone or cross a DST change.
        let utcDay = floor(start.timeIntervalSince1970 / 86400) * 86400
        var transits: [Date] = []
        for day in -1...2 {
            let midnight = Date(timeIntervalSince1970: utcDay + Double(day) * 86400)
            var transit = midnight.addingTimeInterval((720 - 4 * longitude) * 60)
            for _ in 0..<6 {
                transit = midnight.addingTimeInterval(
                    (720 - 4 * longitude - Astro.solarElements(transit).equation) * 60)
            }
            transits.append(transit)
        }
        let middle = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        let civilStart = start, civilEnd = end
        noon =
            transits.filter { $0 >= civilStart && $0 < civilEnd }.min {
                abs($0.timeIntervalSince(middle)) < abs($1.timeIntervalSince(middle))
            }
            ?? transits.min { abs($0.timeIntervalSince(middle)) < abs($1.timeIntervalSince(middle)) }!

    }
    // Bracket every crossing at 5-minute steps, then bisect to <1 second.
    // No sunrise/moonrise is a valid result during polar day/night or a moonless civil day.
    static func crossings(start: Date, end: Date, threshold: Double, position: (Date) -> Double) -> [(Date, Bool)] {
        var output: [(Date, Bool)] = []
        var a = start
        var fa = position(start) - threshold
        while a < end {
            let b = min(end, a.addingTimeInterval(300))
            let fb = position(b) - threshold
            if (fa < 0) != (fb < 0) {
                var lo = a
                var hi = b
                for _ in 0..<12 {
                    let m = lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2)
                    if (position(m) - threshold < 0) == (fa < 0) { lo = m } else { hi = m }
                }
                output.append((lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2), fb > fa))
            }
            a = b
            fa = fb
        }
        return output
    }
    var dayLength: TimeInterval {
        var last = start
        var up = Astro.sun(start, latitude: latitude, longitude: longitude).elevation >= -0.833
        var total = 0.0
        for event in sunEvents where event.name == "Sunrise" || event.name == "Sunset" {
            if up { total += event.date.timeIntervalSince(last) }
            up = event.name == "Sunrise"
            last = event.date
        }
        if up { total += end.timeIntervalSince(last) }
        return total
    }
    func lighting(heading: Double) -> [(String, Date)] {
        var best: [String: (Date, Double)] = [:]
        for offset in stride(from: 0.0, to: end.timeIntervalSince(start), by: 600) {
            let date = start.addingTimeInterval(offset)
            let p = Astro.sun(date, latitude: latitude, longitude: longitude)
            guard p.elevation > 0 else { continue }
            let angle = Astro.angularDifference(p.azimuth, heading)
            // Camera faces the subject: sun in the shooting direction is behind the subject.
            let type = angle < 45 ? "Backlight" : angle > 135 ? "Front light" : "Side light"
            let ideal = type == "Backlight" ? 0.0 : type == "Front light" ? 180.0 : 90.0
            let score = abs(angle - ideal) + p.elevation * 0.3
            if best[type] == nil || score < best[type]!.1 { best[type] = (date, score) }
        }
        return ["Backlight", "Side light", "Front light"].compactMap { key in best[key].map { (key, $0.0) } }
    }
}

@MainActor enum DayPlanCache {
    private static var entries: [String: DayPlan] = [:]
    static func plan(date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) -> DayPlan {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let key = "\(cal.startOfDay(for:date).timeIntervalSince1970)|\(latitude)|\(longitude)|\(timeZone.identifier)"
        if let value = entries[key] { return value }
        let value = DayPlan(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
        if entries.count >= 12 { entries.removeAll() }
        entries[key] = value
        return value
    }
}
