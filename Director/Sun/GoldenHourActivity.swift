import ActivityKit
import Foundation

// Starts the golden hour countdown on the Lock Screen and Dynamic Island for the
// selected place and day. Only one runs at a time; after sunset it counts down blue
// hour, then stays at zero until iOS removes it.
@MainActor
enum GoldenHourActivityController {
    enum Failure: LocalizedError {
        case disabled, noEveningLight
        var errorDescription: String? {
            switch self {
            case .disabled: String(localized: "Live Activities are turned off for Director in iPhone Settings.")
            case .noEveningLight: String(localized: "There is no golden hour left on this day.")
            }
        }
    }

    static func start(place: String, date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) async throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw Failure.disabled }
        let day = GoldenHourDay(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
        guard let golden = day.goldenStart, let sunset = day.sunset, sunset > Date() else {
            throw Failure.noEveningLight
        }
        for activity in Activity<GoldenHourAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        // Stale at sunset: that redraw is what turns the countdown to sunset into the blue hour one.
        let state = GoldenHourAttributes.ContentState(goldenStart: golden, sunset: sunset, blueEnd: day.blueEnd)
        _ = try Activity.request(
            attributes: GoldenHourAttributes(place: place), content: ActivityContent(state: state, staleDate: sunset),
            pushType: nil)
    }
}
