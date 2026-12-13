import CoreLocation
import Foundation

// What Home's hero (and the golden hour widgets) say about the light right now,
// from today's events (GoldenHourDay, the same times the Live Activity uses): the
// next moment to count down to, or the light that is on and when it ends. Shared
// with the widget extension.
struct HomeLight: Equatable {
    enum Kind: Equatable {
        case sunriseIn  // night or early morning: counting down to sunrise
        case goldenNow  // a golden hour is on; counting down to its end
        case goldenIn  // daytime: counting down to the evening golden hour
        case blueNow  // after sunset: counting down to the end of the blue hour
    }

    let kind: Kind
    // The moment the hero counts down to.
    let target: Date

    // `tomorrowSunrise` covers the hours after today's blue hour. Nil when there is
    // nothing to count down to (polar day or night), so Home shows the lens instead.
    init?(now: Date, today: GoldenHourDay, tomorrowSunrise: Date?) {
        if let sunrise = today.sunrise, now < sunrise {
            (kind, target) = (.sunriseIn, sunrise)
            return
        }
        if let end = today.morningGoldenEnd, now < end, today.sunrise != nil {
            (kind, target) = (.goldenNow, end)
            return
        }
        switch today.phase(at: now) {
        case .beforeGolden(let start): (kind, target) = (.goldenIn, start)
        case .golden(let until): (kind, target) = (.goldenNow, until)
        case .blue(let until): (kind, target) = (.blueNow, until)
        case .done:
            guard let tomorrowSunrise, tomorrowSunrise > now else { return nil }
            (kind, target) = (.sunriseIn, tomorrowSunrise)
        }
    }

    // The hero's label above the countdown.
    var title: String {
        switch kind {
        case .sunriseIn: String(localized: "Sunrise in")
        case .goldenNow: String(localized: "Golden hour now")
        case .goldenIn: String(localized: "Golden hour in")
        case .blueNow: String(localized: "Blue hour now")
        }
    }

    // The status pill: what the target moment is, and its time.
    var status: String {
        let time = target.formatted(date: .omitted, time: .shortened)
        switch kind {
        case .sunriseIn: return String(localized: "Sunrise · \(time)")
        case .goldenNow: return String(localized: "Golden hour · until \(time)")
        case .goldenIn: return String(localized: "Golden hour · \(time)")
        case .blueNow: return String(localized: "Blue hour · until \(time)")
        }
    }

    // The countdown split for the hero: hours at full weight with the minutes
    // faded ("2" "h 14"), or minutes with the unit faded ("38" " min").
    static func countdown(from now: Date, to target: Date) -> (whole: String, rest: String) {
        // Whole seconds first, so floating-point noise never adds a minute.
        let seconds = target.timeIntervalSince(now).rounded()
        let minutes = max(1, Int((seconds / 60).rounded(.up)))
        if minutes >= 60 {
            let rest = String(format: "%02d", minutes % 60)
            return ("\(minutes / 60)", String(localized: "h \(rest)"))
        }
        return ("\(minutes)", " " + String(localized: "min"))
    }
}

#if DEBUG
    // Screenshot hook for development builds only: `-director-debug-light golden`
    // (or `day`) pins Home to Casablanca, ten minutes into today's evening golden
    // hour or 2 h 14 before it, so both moods can be captured on a simulator.
    enum HomeLightDebug {
        static var pinned: (location: CLLocation, now: Date)? {
            guard let value = UserDefaults.standard.string(forKey: "director-debug-light") else { return nil }
            let location = CLLocation(latitude: 33.5731, longitude: -7.5898)
            let today = GoldenHourDay(
                date: Date(), latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                timeZone: .current)
            guard let start = today.goldenStart else { return nil }
            switch value {
            case "golden": return (location, start.addingTimeInterval(600))
            case "day": return (location, start.addingTimeInterval(-(2 * 3600 + 14 * 60)))
            default: return nil
            }
        }
    }
#endif
