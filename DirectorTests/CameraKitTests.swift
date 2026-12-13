import XCTest

@testable import Director

@MainActor
final class CameraKitTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "kits-" + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testKitAppliesOpticsAndKeepsOverlays() {
        var source = CameraSetup()
        source.cameraID = "red-vraptor"
        source.lensID = "cooke-anamorphic-ff"
        source.focal = 75
        source.squeeze = 1.8
        source.aspectID = "2.39"
        source.reducer = 0.71
        let kit = CameraKit(name: "RED anamorphic", setup: source)
        var current = CameraSetup()
        current.thirds = false
        current.golden = true
        current.mask = 0.4
        let applied = kit.applied(to: current)
        XCTAssertEqual(applied.cameraID, "red-vraptor")
        XCTAssertEqual(applied.lensID, "cooke-anamorphic-ff")
        XCTAssertEqual(applied.focal, 75)
        XCTAssertEqual(applied.squeeze, 1.8)
        XCTAssertEqual(applied.reducer, 0.71)
        XCTAssertEqual(applied.aspectID, "2.39")
        XCTAssertFalse(applied.thirds)
        XCTAssertTrue(applied.golden)
        XCTAssertEqual(applied.mask, 0.4)
        XCTAssertTrue(kit.matches(applied))
        XCTAssertFalse(kit.matches(CameraSetup()))
    }

    func testStorePersistsRenamesAndRemoves() {
        let d = defaults()
        let store = CameraKitStore(defaults: d)
        store.add(name: "  FX3 primes  ", setup: CameraSetup())
        store.add(name: "", setup: CameraSetup())
        XCTAssertEqual(store.kits.count, 2)
        XCTAssertEqual(store.kits[1].name, "FX3 primes")
        XCTAssertFalse(store.kits[0].name.isEmpty)
        let reopened = CameraKitStore(defaults: d)
        XCTAssertEqual(reopened.kits.map(\.name), store.kits.map(\.name))
        reopened.rename(reopened.kits[1], to: "Night exteriors")
        reopened.remove(reopened.kits[0])
        XCTAssertEqual(CameraKitStore(defaults: d).kits.map(\.name), ["Night exteriors"])
    }

    func testOlderKitJSONWithMissingKeysStillLoads() throws {
        let json = #"[{"name":"Old","cameraID":"arri-alexa-35","lensID":"spherical-primes","focal":50}]"#
        let kits = try JSONDecoder().decode([CameraKit].self, from: Data(json.utf8))
        XCTAssertEqual(kits.first?.name, "Old")
        XCTAssertEqual(kits.first?.reducer, 1)
        XCTAssertEqual(kits.first?.aspectID, CameraSetup().aspectID)
    }

    func testFreeTierOnlyAppliesFreeKits() {
        let free = CameraKit(name: "Free", setup: CameraSetup())
        XCTAssertTrue(free.isAllowed(isPro: false))
        var pro = CameraSetup()
        pro.lensID = "zeiss-supreme-prime"
        XCTAssertFalse(CameraKit(name: "Pro", setup: pro).isAllowed(isPro: false))
        XCTAssertTrue(CameraKit(name: "Pro", setup: pro).isAllowed(isPro: true))
        var reduced = CameraSetup()
        reduced.reducer = 0.71
        XCTAssertFalse(CameraKit(name: "Reducer", setup: reduced).isAllowed(isPro: false))
    }

    func testKitLinkRoundTripsAndRejectsForeignURLs() throws {
        var setup = CameraSetup()
        setup.cameraID = "red-komodo"
        setup.lensID = "atlas-orion"
        setup.squeeze = 2
        setup.focal = 40
        let kit = CameraKit(name: "Komodo anamorphic", setup: setup)
        let url = try XCTUnwrap(CameraKitLink.url(for: kit))
        XCTAssertEqual(url.scheme, "director")
        let decoded = try XCTUnwrap(CameraKitLink.kit(from: url))
        XCTAssertEqual(decoded.name, "Komodo anamorphic")
        XCTAssertTrue(decoded.matches(setup))
        XCTAssertNil(CameraKitLink.kit(from: URL(string: "https://example.com/kit?d=abc")!))
        XCTAssertNil(CameraKitLink.kit(from: URL(string: "director://kit?d=not-json")!))
        XCTAssertNotNil(CameraKitLink.qrImage(for: kit))
        let store = CameraKitStore(defaults: defaults())
        store.importKit(decoded)
        store.importKit(decoded)
        XCTAssertEqual(store.kits.count, 2)
        XCTAssertNotEqual(store.kits[0].id, store.kits[1].id)
    }
}
