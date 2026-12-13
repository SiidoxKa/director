import XCTest

@testable import Director

final class DeepLinkTests: XCTestCase {
    private func link(_ string: String) -> DirectorDeepLink? {
        URL(string: string).flatMap(DirectorDeepLink.init(url:))
    }

    func testKnownLinksParse() {
        XCTAssertEqual(link("director://viewfinder"), .viewfinder)
        XCTAssertEqual(link("director://sun"), .sun)
        XCTAssertEqual(link("director://scout"), .scout)
        XCTAssertEqual(link("director://scout/new"), .newLocation)
    }

    func testCaseAndTrailingSlashAreTolerated() {
        XCTAssertEqual(link("DIRECTOR://Sun"), .sun)
        XCTAssertEqual(link("director://scout/"), .scout)
        XCTAssertEqual(link("director://scout/new/"), .newLocation)
    }

    func testEveryLinkRoundTrips() {
        for item in DirectorDeepLink.allCases {
            XCTAssertEqual(DirectorDeepLink(url: item.url), item, item.url.absoluteString)
        }
        XCTAssertEqual(DirectorDeepLink.newLocation.url.absoluteString, "director://scout/new")
        XCTAssertEqual(DirectorDeepLink.viewfinder.url.absoluteString, "director://viewfinder")
    }

    func testUnknownOrMalformedLinksAreIgnored() {
        for string in [
            "director://", "director://settings", "director://scout/old", "director://scout/new/extra",
            "director://sun?x=1", "director://sun#top", "director://user@sun", "director://sun:80",
            "https://sun", "https://example.com/director/sun", "steady://sun", "director:sun", "director://viewfinder2",
        ] {
            XCTAssertNil(link(string), string)
        }
    }

    // Kit links stay with CameraKitLink, so the camera kit alert behaves as before.
    func testKitLinksAreNotToolLinks() {
        let url = CameraKitLink.url(for: CameraKit(name: "Kit", setup: CameraSetup()))
        XCTAssertNotNil(url)
        if let url {
            XCTAssertNil(DirectorDeepLink(url: url))
            XCTAssertNotNil(CameraKitLink.kit(from: url))
        }
    }

    // Every incoming link is either a tool, a kit to offer, or ignored.
    func testIncomingLinksRouteToToolOrKit() throws {
        let kit = CameraKit(name: "Night kit", setup: CameraSetup())
        let kitURL = try XCTUnwrap(CameraKitLink.url(for: kit))
        guard case .kit(let received) = IncomingLink(url: kitURL) else {
            return XCTFail("A kit link must offer the kit")
        }
        XCTAssertEqual(received.name, "Night kit")
        XCTAssertEqual(received.cameraID, kit.cameraID)
        XCTAssertEqual(IncomingLink(url: DirectorDeepLink.newLocation.url), .tool(.newLocation))
        XCTAssertEqual(IncomingLink(url: DirectorDeepLink.sun.url), .tool(.sun))
        for string in ["director://kit", "director://kit?d=!!!", "director://settings", "https://example.com"] {
            XCTAssertNil(IncomingLink(url: try XCTUnwrap(URL(string: string))), string)
        }
    }
}
