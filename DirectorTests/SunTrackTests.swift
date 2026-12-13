import XCTest
import simd

@testable import Director

final class SunTrackTests: XCTestCase {
    private let casablanca = TimeZone(identifier: "Africa/Casablanca")!

    func testSkyDirectionUsesARKitGravityAndHeadingAxes() {
        // +X east, +Y up, −Z true north.
        assertVector(SkyDirection.vector(azimuth: 0, elevation: 0), SIMD3(0, 0, -1))
        assertVector(SkyDirection.vector(azimuth: 90, elevation: 0), SIMD3(1, 0, 0))
        assertVector(SkyDirection.vector(azimuth: 180, elevation: 0), SIMD3(0, 0, 1))
        assertVector(SkyDirection.vector(azimuth: 270, elevation: 0), SIMD3(-1, 0, 0))
        assertVector(SkyDirection.vector(azimuth: 123, elevation: 90), SIMD3(0, 1, 0))
        // A +10° correction draws a north object where 10° east would be.
        assertVector(
            SkyDirection.vector(azimuth: 0, elevation: 0, headingOffset: 10), SkyDirection.vector(azimuth: 10, elevation: 0))
        XCTAssertEqual(simd_length(SkyDirection.vector(azimuth: 37, elevation: 52)), 1, accuracy: 1e-12)
    }

    func testHeadingAndTurnDirection() {
        XCTAssertEqual(SkyDirection.heading(of: SIMD3(0, 0, -1)), 0, accuracy: 1e-9)
        XCTAssertEqual(SkyDirection.heading(of: SIMD3(1, 0.4, 0)), 90, accuracy: 1e-9)
        XCTAssertEqual(SkyDirection.heading(of: SIMD3(-1, 0, 0)), 270, accuracy: 1e-9)
        XCTAssertEqual(SkyDirection.turn(fromHeading: 350, toAzimuth: 10), 20, accuracy: 1e-9)
        XCTAssertEqual(SkyDirection.turn(fromHeading: 10, toAzimuth: 350), -20, accuracy: 1e-9)
        XCTAssertEqual(SkyDirection.turn(fromHeading: 90, toAzimuth: 225), 135, accuracy: 1e-9)
    }

    func testCasablancaMatchesIndependentSunTrackerReading() throws {
        // Owner's reference app, Casablanca, 25 Oct 2026 10:58 local:
        // elevation 40.8°, angle 155.0°, rise 06:43, set 17:45.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = casablanca
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 10, minute: 58)))
        let (lat, lon) = (33.5731, -7.5898)
        let sun = Astro.sun(date, latitude: lat, longitude: lon)
        XCTAssertEqual(sun.elevation, 40.8, accuracy: 0.6)
        XCTAssertEqual(sun.azimuth, 155.0, accuracy: 0.6)
        let plan = DayPlan(date: date, latitude: lat, longitude: lon, timeZone: casablanca)
        func minutes(_ name: String) throws -> Int {
            let event = try XCTUnwrap(plan.sunEvents.first { $0.name == name })
            let c = cal.dateComponents([.hour, .minute], from: event.date)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
        XCTAssertEqual(try minutes("Sunrise"), 6 * 60 + 43, accuracy: 2)
        XCTAssertEqual(try minutes("Sunset"), 17 * 60 + 45, accuracy: 2)
    }

    func testTrackHasSeasonalPathsAndHourMarkers() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = casablanca
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12)))
        let track = SunTrack.build(date: date, latitude: 33.5731, longitude: -7.5898, timeZone: casablanca)
        XCTAssertEqual(track.paths.map(\.kind), SunTrack.Kind.allCases)
        for path in track.paths {
            XCTAssertEqual(path.samples.count, 145, "\(path.kind)")
            XCTAssertTrue(path.hours.allSatisfy { $0.elevation > 0 })
            XCTAssertTrue(path.hours.allSatisfy { cal.component(.minute, from: $0.date) == 0 })
        }
        func peak(_ kind: SunTrack.Kind) -> Double {
            track.paths.first { $0.kind == kind }!.samples.map(\.elevation).max()!
        }
        // Noon elevation is 90° − latitude + declination: ~80° in June, ~33° in December.
        XCTAssertEqual(peak(.juneSolstice), 79.9, accuracy: 0.5)
        XCTAssertEqual(peak(.decemberSolstice), 33.0, accuracy: 0.5)
        XCTAssertEqual(peak(.equinox), 56.4, accuracy: 0.8)
        XCTAssertGreaterThan(peak(.day), peak(.decemberSolstice))
        XCTAssertLessThan(peak(.day), peak(.equinox))
        // At the equinox the sun rises close to due east.
        let equinox = track.paths.first { $0.kind == .equinox }!
        let rise = try XCTUnwrap(equinox.samples.first { $0.elevation > 0 })
        XCTAssertEqual(rise.azimuth, 90, accuracy: 3)
    }

    func testSunriseAndSunsetCrossingsMatchTheDayPlan() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = casablanca
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12)))
        let (lat, lon) = (33.5731, -7.5898)
        let track = SunTrack.build(date: date, latitude: lat, longitude: lon, timeZone: casablanca)
        let day = try XCTUnwrap(track.paths.first { $0.kind == .day })
        let plan = DayPlan(date: date, latitude: lat, longitude: lon, timeZone: casablanca)
        let rise = try XCTUnwrap(plan.sunEvents.first { $0.name == "Sunrise" }).date
        let set = try XCTUnwrap(plan.sunEvents.first { $0.name == "Sunset" }).date
        // Within a few seconds of the independent day-plan solver, at the standard horizon.
        XCTAssertEqual(try XCTUnwrap(day.sunrise).date.timeIntervalSince1970, rise.timeIntervalSince1970, accuracy: 30)
        XCTAssertEqual(try XCTUnwrap(day.sunset).date.timeIntervalSince1970, set.timeIntervalSince1970, accuracy: 30)
        XCTAssertEqual(try XCTUnwrap(day.sunrise).elevation, SunTrack.horizon, accuracy: 0.05)
        // Late October in Casablanca: sunrise south of east, sunset south of west.
        XCTAssertGreaterThan(try XCTUnwrap(day.sunrise).azimuth, 90)
        XCTAssertLessThan(try XCTUnwrap(day.sunset).azimuth, 270)
        // The June path rises north of east.
        let june = try XCTUnwrap(track.paths.first { $0.kind == .juneSolstice })
        XCTAssertLessThan(try XCTUnwrap(june.sunrise).azimuth, 90)
    }

    func testPolarNightHasNoCrossings() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Arctic/Longyearbyen")!
        let date = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12)))
        let track = SunTrack.build(date: date, latitude: 78.22, longitude: 15.65, timeZone: cal.timeZone)
        let day = try XCTUnwrap(track.paths.first { $0.kind == .day })
        XCTAssertNil(day.sunrise)
        XCTAssertNil(day.sunset)
    }

    func testBearingLabels() {
        XCTAssertEqual(SkyProjector.bearingLabel(240), "240°")
        XCTAssertEqual(SkyProjector.bearingLabel(0), String(localized: "N"))
    }

    func testGoldenHourPhasesForWidgetAndLiveActivity() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let day = GoldenHourDay(
            sunrise: base.addingTimeInterval(-36_000), morningGoldenEnd: nil, goldenStart: base.addingTimeInterval(3600),
            sunset: base.addingTimeInterval(7200), blueEnd: base.addingTimeInterval(8100))
        XCTAssertEqual(day.phase(at: base), .beforeGolden(base.addingTimeInterval(3600)))
        XCTAssertEqual(day.phase(at: base.addingTimeInterval(4000)), .golden(until: base.addingTimeInterval(7200)))
        XCTAssertEqual(day.phase(at: base.addingTimeInterval(7500)), .blue(until: base.addingTimeInterval(8100)))
        XCTAssertEqual(day.phase(at: base.addingTimeInterval(9000)), .done)
        XCTAssertEqual(day.refreshDates(after: base.addingTimeInterval(4000)).count, 2)
    }

    private func assertVector(_ a: SIMD3<Double>, _ b: SIMD3<Double>, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: 1e-9, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: 1e-9, line: line)
        XCTAssertEqual(a.z, b.z, accuracy: 1e-9, line: line)
    }
}
