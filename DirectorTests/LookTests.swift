import CoreImage
import XCTest

@testable import Director

final class LookTests: XCTestCase {
    func testCubeParserReadsSizeDomainAndOrder() throws {
        // A 2×2×2 identity cube, red changing fastest.
        let text = """
            TITLE "Identity"
            # comment
            LUT_3D_SIZE 2
            DOMAIN_MIN 0 0 0
            DOMAIN_MAX 1 1 1
            0 0 0
            1 0 0
            0 1 0
            1 1 0
            0 0 1
            1 0 1
            0 1 1
            1 1 1
            """
        let (size, data) = try XCTUnwrap(CubeLUT.parse(text))
        XCTAssertEqual(size, 2)
        XCTAssertEqual(data.count, 8 * 4 * MemoryLayout<Float>.size)
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        XCTAssertEqual(Array(floats[4..<8]), [1, 0, 0, 1])
    }

    func testCubeParserRejectsIncompleteAndOneDimensionalLUTs() {
        XCTAssertNil(CubeLUT.parse("LUT_3D_SIZE 2\n0 0 0\n1 1 1"))
        XCTAssertNil(CubeLUT.parse("LUT_1D_SIZE 4\n0 0 0\n1 1 1"))
        XCTAssertNil(CubeLUT.parse("garbage"))
    }

    func testLooksKeepGeometryAndRoundTripIDs() {
        let image = CIImage(color: CIColor(red: 0.5, green: 0.4, blue: 0.3)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48))
        let renderer = LookRenderer()
        for look in ViewfinderLook.builtIn {
            XCTAssertEqual(renderer.apply(look, to: image).extent, image.extent, look.id)
            XCTAssertEqual(ViewfinderLook(id: look.id), look)
        }
        XCTAssertEqual(ViewfinderLook(id: "lut:Kodak.cube"), .lut(name: "Kodak.cube"))
        XCTAssertEqual(ViewfinderLook(id: "unknown"), .natural)
        XCTAssertThrowsError(try LUTLibrary.url(for: "../escape.cube"))
    }
}
