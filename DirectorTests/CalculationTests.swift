import ImageIO
import PDFKit
import SwiftData
import UIKit
import XCTest

@testable import Director

final class CalculationTests: XCTestCase {
    func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    func testSolarPositionsAgainstNOAAsPublicCalculator() {
        // Numeric fixtures generated from NOAA main.js, geometric (pre-refraction) elevations.
        // Source and all values are retained in DirectorTests/Fixtures/noaa-reference-fixtures.json.
        let fixtures: [(String, Double, Double, Double, Double)] = [
            ("2003-10-17T19:30:30Z", 39.742476, -105.1786, 194.34258286147949, 39.87207442406391),
            ("2024-06-21T12:00:00Z", 51.4779, 0, 179.06085143684265, 61.95688165723398),
            ("2024-12-21T04:00:00Z", -33.8688, 151.2093, 282.28523504728696, 60.46229332347547),
            ("2024-03-20T12:00:00Z", 0, 0, 85.38734163850235, 88.17140621616883),
            ("2024-10-01T14:00:00Z", 31.6295, -7.9811, 218.24694211852085, 47.748734048957445),
        ]
        for (time, lat, lon, az, el) in fixtures {
            let value = Astro.sun(date(time), latitude: lat, longitude: lon)
            XCTAssertEqual(value.azimuth, az, accuracy: 0.00001)
            XCTAssertEqual(value.elevation, el, accuracy: 0.00001)
        }
    }
    func testMoonAgainstMeeusExample47A() {
        let p = Lunar.ecliptic(date("1992-04-12T00:00:00Z"))
        XCTAssertEqual(p.longitude, 133.162655, accuracy: 0.03)
        XCTAssertEqual(p.latitude, -3.229126, accuracy: 0.03)
        XCTAssertEqual(p.distance, 368409.7, accuracy: 150)
    }
    func testMoonPhaseNewAndFull() {
        let new = Lunar.phase(date("2024-04-08T18:21:00Z"))
        let full = Lunar.phase(date("2024-04-23T23:49:00Z"))
        XCTAssertLessThan(new.illumination, 0.005)
        XCTAssertGreaterThan(full.illumination, 0.995)
        XCTAssertLessThan(min(new.fraction, 1 - new.fraction), 0.01)
    }
    func testPolarDayNightAndDSTCivilDays() {
        let summer = DayPlan(
            date: date("2024-06-21T12:00:00Z"), latitude: 78, longitude: 15, timeZone: TimeZone(secondsFromGMT: 0)!)
        let winter = DayPlan(
            date: date("2024-12-21T12:00:00Z"), latitude: 78, longitude: 15, timeZone: TimeZone(secondsFromGMT: 0)!)
        XCTAssertEqual(summer.dayLength, 86400, accuracy: 1)
        XCTAssertEqual(winter.dayLength, 0, accuracy: 1)
        let spring = DayPlan(
            date: date("2024-03-10T12:00:00Z"), latitude: 40.7, longitude: -74,
            timeZone: TimeZone(identifier: "America/New_York")!)
        let fall = DayPlan(
            date: date("2024-11-03T12:00:00Z"), latitude: 40.7, longitude: -74,
            timeZone: TimeZone(identifier: "America/New_York")!)
        XCTAssertEqual(spring.end.timeIntervalSince(spring.start), 23 * 3600)
        XCTAssertEqual(fall.end.timeIntervalSince(fall.start), 25 * 3600)
        XCTAssertTrue(spring.sunEvents.allSatisfy { $0.date >= spring.start && $0.date < spring.end })
    }
    func testSolarTransitAndLightSuggestions() {
        let day = date("2024-06-21T12:00:00Z")
        let plan = DayPlan(date: day, latitude: 51.4779, longitude: 0, timeZone: TimeZone(secondsFromGMT: 0)!)
        // NOAA's equation-of-time function independently solved at transit (UTC).
        XCTAssertEqual(plan.noon.timeIntervalSince1970, date("2024-06-21T12:01:55Z").timeIntervalSince1970, accuracy: 1)
        let pole = DayPlan(date: day, latitude: 90, longitude: 0, timeZone: TimeZone(secondsFromGMT: 0)!)
        XCTAssertEqual(pole.noon, plan.noon)
        let suggestions = plan.lighting(heading: 90)
        XCTAssertEqual(Set(suggestions.map(\.0)), Set(["Backlight", "Side light", "Front light"]))
        for (kind, time) in suggestions {
            let position = Astro.sun(time, latitude: 51.4779, longitude: 0)
            XCTAssertGreaterThan(position.elevation, 0)
            let difference = Astro.angularDifference(position.azimuth, 90)
            if kind == "Backlight" { XCTAssertLessThan(difference, 45) }
            if kind == "Front light" { XCTAssertGreaterThan(difference, 135) }
        }
        let winter = DayPlan(
            date: date("2024-12-21T12:00:00Z"), latitude: 90, longitude: 0, timeZone: TimeZone(secondsFromGMT: 0)!)
        XCTAssertTrue(winter.lighting(heading: 90).isEmpty)
    }
    func testHorizonEventsActuallyCrossTheirElevation() {
        let plan = DayPlan(
            date: date("2024-06-21T12:00:00Z"), latitude: 51.4779, longitude: 0, timeZone: TimeZone(secondsFromGMT: 0)!)
        let rise = plan.sunEvents.first { $0.name == "Sunrise" }!
        let set = plan.sunEvents.first { $0.name == "Sunset" }!
        XCTAssertEqual(Astro.sun(rise.date, latitude: 51.4779, longitude: 0).elevation, -0.833, accuracy: 0.002)
        XCTAssertLessThan(
            Astro.sun(rise.date.addingTimeInterval(-60), latitude: 51.4779, longitude: 0).elevation, -0.833)
        XCTAssertGreaterThan(
            Astro.sun(rise.date.addingTimeInterval(60), latitude: 51.4779, longitude: 0).elevation, -0.833)
        XCTAssertGreaterThan(set.date.timeIntervalSince(rise.date), 16 * 3600)
    }
    func testFOVAspectAnamorphicAndCropLimits() {
        XCTAssertEqual(FramingMath.fov(sensor: 36, focal: 50), 39.5977527, accuracy: 0.00001)
        let a = FramingMath.aperture(width: 36, height: 24, squeeze: 2, aspect: 2.39)
        XCTAssertEqual(a.0, 57.36, accuracy: 0.00001)
        XCTAssertEqual(a.1, 24)
        let vertical = FramingMath.aperture(width: 36, height: 24, squeeze: 1, aspect: 9.0 / 16)
        XCTAssertEqual(vertical.0, 13.5)
        XCTAssertEqual(vertical.1, 24)
        XCTAssertLessThan(
            FramingMath.zoom(
                phoneHorizontalFOV: 60, nativeAspect: 4.0 / 3, portrait: true, targetWidth: 36, focal: 10,
                aspect: 16.0 / 9), 1)
        XCTAssertGreaterThan(
            FramingMath.zoom(
                phoneHorizontalFOV: 60, nativeAspect: 4.0 / 3, portrait: true, targetWidth: 36, focal: 100,
                aspect: 16.0 / 9), 1)
    }
    func testShadowsAndCompassWrap() {
        XCTAssertEqual(Astro.shadowRatio(elevation: 45)!, 1, accuracy: 1e-10)
        XCTAssertNil(Astro.shadowRatio(elevation: 0))
        XCTAssertNil(Astro.shadowRatio(elevation: -10))
        XCTAssertEqual(Astro.angularDifference(359, 1), 2)
        XCTAssertEqual(Astro.wrap(-1), 359)
    }
    func testCameraCatalogHasSourcesAndValidModes() throws {
        let catalog = try CameraCatalog.result.get()
        XCTAssertEqual(catalog.cameras.count, 12)
        XCTAssertEqual(Set(catalog.cameras.map(\.id)).count, 12)
        for c in catalog.cameras {
            XCTAssertTrue(c.source.hasPrefix("https://"))
            XCTAssertFalse(c.sourceNote.isEmpty)
            for mode in c.modes {
                XCTAssertGreaterThan(mode.width, 0)
                XCTAssertLessThanOrEqual(mode.width, c.sensorWidth + 0.001)
                XCTAssertLessThanOrEqual(mode.height, c.sensorHeight + 0.001)
            }
        }
    }
    func testBrandLensSeriesHaveSourcesAndPublishedFocalLengths() throws {
        let catalog = try CameraCatalog.result.get()
        XCTAssertEqual(Set(catalog.lensSets.map(\.id)).count, catalog.lensSets.count)
        let brands = catalog.lensSets.filter { $0.brand != nil }
        XCTAssertEqual(
            Set(brands.compactMap(\.brand)), ["ARRI", "ZEISS", "Cooke", "Leitz", "Sigma", "Canon", "Atlas", "DZOFilm"])
        for lens in brands {
            XCTAssertTrue(lens.source?.hasPrefix("https://") == true, lens.id)
            XCTAssertEqual(lens.focalLengths, lens.focalLengths.sorted(), lens.id)
            XCTAssertTrue([1, 1.8, 2].contains(lens.squeeze ?? 0), lens.id)
        }
        // Spot checks against the manufacturers' published ranges.
        let byID = Dictionary(uniqueKeysWithValues: catalog.lensSets.map { ($0.id, $0) })
        XCTAssertEqual(byID["arri-signature-prime"]?.focalLengths.count, 16)
        XCTAssertEqual(byID["cooke-s4i"]?.focalLengths.count, 18)
        XCTAssertEqual(byID["cooke-anamorphic-ff"]?.squeeze, 1.8)
        XCTAssertEqual(byID["arri-master-anamorphic"]?.squeeze, 2)
        // The free lens set is unchanged and remains generic.
        XCTAssertNil(byID[FeatureAccess.freeLensSetID]?.brand)
        XCTAssertFalse(FeatureAccess.allowsLensSet("zeiss-supreme-prime", isPro: false))
    }
    func testZIPCRCAndCentralDirectory() throws {
        XCTAssertEqual(StoredZip.crc32(Data("123456789".utf8)), 0xcbf4_3926)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let input = folder.appendingPathComponent("a.txt")
        let zip = folder.appendingPathComponent("a.zip")
        try Data("location scout".utf8).write(to: input)
        try StoredZip.write([.init(name: "a.txt", url: input)], to: zip)
        let data = try Data(contentsOf: zip)
        XCTAssertEqual(Array(data.prefix(4)), [0x50, 0x4b, 0x03, 0x04])
        XCTAssertTrue(data.range(of: Data([0x50, 0x4b, 0x01, 0x02])) != nil)
        XCTAssertThrowsError(try StoredZip.write([.init(name: "../escape", url: input)], to: zip))
    }
    @MainActor func testFrameRenderingPreservesPixelBoundsRotationAndWatermark() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 640, height: 480), format: format).image { c in
            UIColor.darkGray.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            UIColor.orange.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
        }
        var info = CaptureInfo(
            cameraID: "test", camera: "Test camera", lens: "Test lens", focal: 35,
            aspect: 16.0 / 9, squeeze: 1, width: 36, height: 24)
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 1))
        let pro = try XCTUnwrap(FrameCapture.render(data, info: info, watermark: false))
        let free = try XCTUnwrap(FrameCapture.render(data, info: info, watermark: true))
        let clean = try XCTUnwrap(UIImage(data: pro.clean)?.cgImage)
        XCTAssertEqual(clean.width, 640)
        XCTAssertEqual(clean.height, 360)
        XCTAssertGreaterThan(try XCTUnwrap(UIImage(data: pro.annotated)?.cgImage).height, clean.height)
        XCTAssertNotEqual(pro.clean, free.clean)
        let rotated = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(rotated, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(
            destination, try XCTUnwrap(image.cgImage), [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        info.aspect = 9.0 / 16
        let portrait = try XCTUnwrap(FrameCapture.render(rotated as Data, info: info, watermark: false))
        let pixels = try XCTUnwrap(UIImage(data: portrait.clean)?.cgImage)
        XCTAssertEqual(pixels.width, 360)
        XCTAssertEqual(pixels.height, 640)
        info.aspect = .infinity
        XCTAssertNil(FrameCapture.render(data, info: info, watermark: false))
    }
    @MainActor func testPDFPaginatesLongNotesAndBrandsEveryPage() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let location = ReportLocation(
            name: "Test location", address: "Reference fixture · not customer data", status: "confirmed",
            notes: String(repeating: "A long scouting note with technical detail. ", count: 1000),
            contacts: "Test contact", checklist: ["Power: three phase"], media: [], latitude: 31.6295,
            longitude: -7.9811,
            shoot: date("2024-10-01T14:00:00Z"), timeZone: "UTC", heading: nil, mapData: nil)
        let identity = ReportIdentity(
            company: "TEST COMPANY", person: "Test director", logo: nil, isPro: true, title: "Test project",
            crew: "Test crew", coverPath: nil, language: "fr")
        try ScoutPDF.write(locations: [location], identity: identity, to: url)
        let doc = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertGreaterThan(doc.pageCount, 3)
        XCTAssertTrue(doc.string?.contains("Notes") == true)
        XCTAssertTrue(doc.string?.contains("Soleil") == true)
        let preview = try XCTUnwrap(doc.page(at: 1)).thumbnail(of: CGSize(width: 900, height: 1274), for: .mediaBox)
        let attachment = XCTAttachment(image: preview)
        attachment.name = "French scout PDF layout"
        attachment.lifetime = .keepAlways
        add(attachment)
        for i in 0..<doc.pageCount { XCTAssertTrue(doc.page(at: i)?.string?.contains("TEST COMPANY") == true) }
    }
}
