import XCTest

@testable import Director

// Sun & Moon shows times in the place's zone and says which offset it used.
final class ZoneTests: XCTestCase {
    private func date(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string)!
    }

    func testOffsetTextFollowsTheChosenDay() throws {
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        XCTAssertEqual(ZoneOffset.text(newYork, at: date("2026-01-15T12:00:00Z")), "GMT-5")
        XCTAssertEqual(ZoneOffset.text(newYork, at: date("2026-07-15T12:00:00Z")), "GMT-4")
        XCTAssertEqual(ZoneOffset.text(try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")), at: Date()), "GMT+9")
        XCTAssertEqual(ZoneOffset.text(try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata")), at: Date()), "GMT+5:30")
        XCTAssertEqual(
            ZoneOffset.text(try XCTUnwrap(TimeZone(identifier: "America/St_Johns")), at: date("2026-01-15T12:00:00Z")),
            "GMT-3:30")
        XCTAssertEqual(ZoneOffset.text(try XCTUnwrap(TimeZone(identifier: "UTC")), at: Date()), "GMT")
    }

    // The same sunset instant reads as Tokyo's late afternoon only in Tokyo's zone; read in
    // another zone it would be a morning time, which is why a remote pin needs its own zone.
    func testRemoteSunsetIsLocalEveningInThePlacesZone() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let dakar = try XCTUnwrap(TimeZone(identifier: "Africa/Dakar"))
        let day = date("2026-12-10T03:00:00Z")
        let plan = DayPlan(date: day, latitude: 35.68, longitude: 139.76, timeZone: tokyo)
        let sunset = try XCTUnwrap(plan.sunEvents.first { $0.name == "Sunset" }?.date)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tokyo
        XCTAssertEqual(calendar.component(.hour, from: sunset), 16)
        calendar.timeZone = dakar
        XCTAssertEqual(calendar.component(.hour, from: sunset), 7)
    }
}
