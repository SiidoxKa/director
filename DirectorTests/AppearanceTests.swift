import SwiftUI
import XCTest

@testable import Director

final class AppearanceTests: XCTestCase {
    // As in Steady, people who never used the Dark mode switch get Dark.
    @MainActor func testNeverChosenAppearanceResolvesToDark() {
        XCTAssertEqual(DirectorAppearance.colorScheme(for: "system"), .dark)
        XCTAssertEqual(DirectorAppearance.colorScheme(for: "dark"), .dark)
        XCTAssertEqual(DirectorAppearance.colorScheme(for: "light"), .light)
        XCTAssertEqual(DirectorAppearance.interfaceStyle(for: "system"), .dark)
        XCTAssertEqual(DirectorAppearance.interfaceStyle(for: "dark"), .dark)
        XCTAssertEqual(DirectorAppearance.interfaceStyle(for: "light"), .light)
    }

    // The glow turns golden only while the sun is in a golden-hour window at the place.
    func testMoodTurnsGoldenOnlyInsideGoldenHour() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Africa/Casablanca"))
        let latitude = 33.5731
        let longitude = -7.5898
        let plan = DayPlan(
            date: Date(timeIntervalSince1970: 1_800_000_000), latitude: latitude, longitude: longitude, timeZone: zone)
        let golden = try XCTUnwrap(plan.sunEvents.first { $0.name == "Evening golden hour begins" }?.date)
        XCTAssertEqual(
            DirectorMood(latitude: latitude, longitude: longitude, now: golden.addingTimeInterval(600)), .golden)
        XCTAssertEqual(DirectorMood(latitude: latitude, longitude: longitude, now: plan.noon), .day)
        XCTAssertEqual(DirectorMood(latitude: nil, longitude: longitude, now: golden.addingTimeInterval(600)), .day)
    }
}
