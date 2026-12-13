import XCTest

@testable import Director

final class HomeLightTests: XCTestCase {
    // A fixed day: 06:00 sunrise, 07:00 morning golden end, 17:00 golden hour,
    // 18:00 sunset, 18:20 end of the blue hour; tomorrow's sunrise at 06:01.
    private let base = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ hour: Double) -> Date { base.addingTimeInterval(hour * 3600) }
    private var day: GoldenHourDay {
        GoldenHourDay(
            sunrise: at(6), morningGoldenEnd: at(7), goldenStart: at(17), sunset: at(18), blueEnd: at(18 + 1.0 / 3))
    }

    // Home's hero counts down to the next moment, or to the end of the light that is on.
    func testHeroFollowsTheDay() throws {
        let tomorrow = at(24 + 6 + 1.0 / 60)
        let cases: [(Double, HomeLight.Kind, Date)] = [
            (5, .sunriseIn, at(6)),
            (6.5, .goldenNow, at(7)),
            (12, .goldenIn, at(17)),
            (17.5, .goldenNow, at(18)),
            (18.1, .blueNow, at(18 + 1.0 / 3)),
            (22, .sunriseIn, tomorrow),
        ]
        for (hour, kind, target) in cases {
            let light = try XCTUnwrap(HomeLight(now: at(hour), today: day, tomorrowSunrise: tomorrow), "\(hour)")
            XCTAssertEqual(light.kind, kind, "\(hour)")
            XCTAssertEqual(light.target, target, "\(hour)")
        }
    }

    // Polar day or night: nothing to count down to, so Home shows the lens instead.
    func testNoEventsGivesNoHero() {
        let empty = GoldenHourDay(sunrise: nil, morningGoldenEnd: nil, goldenStart: nil, sunset: nil, blueEnd: nil)
        XCTAssertNil(HomeLight(now: at(12), today: empty, tomorrowSunrise: nil))
    }

    // Hours with faded minutes, or minutes with a faded unit, never zero.
    func testCountdownSplitsHoursAndMinutes() {
        let hours = HomeLight.countdown(from: at(12), to: at(14 + 14.0 / 60))
        XCTAssertEqual(hours.whole, "2")
        XCTAssertTrue(hours.rest.contains("14"), hours.rest)
        let minutes = HomeLight.countdown(from: at(12), to: at(12 + 38.0 / 60))
        XCTAssertEqual(minutes.whole, "38")
        XCTAssertTrue(minutes.rest.contains("min"), minutes.rest)
        XCTAssertEqual(HomeLight.countdown(from: at(12), to: at(12)).whole, "1")
    }
}
