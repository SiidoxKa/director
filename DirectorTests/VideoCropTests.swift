import CoreGraphics
import XCTest

@testable import Director

final class VideoCropTests: XCTestCase {
    func testLandscapeClipCropsTheCentredFrameAtTheScreenCropScale() throws {
        // 4:3 landscape buffer, no rotation, 2.39 frame, half-scale full-screen crop.
        let plan = try XCTUnwrap(
            VideoCrop.plan(
                naturalSize: CGSize(width: 1920, height: 1440), preferredTransform: .identity, aspect: 2.39,
                cropScale: 0.5))
        XCTAssertEqual(plan.renderSize.width, 960)
        XCTAssertEqual(plan.renderSize.height, 400)
        // The source centre lands on the output centre.
        let centre = CGPoint(x: 960, y: 720).applying(plan.transform)
        XCTAssertEqual(centre.x, 480, accuracy: 0.5)
        XCTAssertEqual(centre.y, 200, accuracy: 0.5)
    }

    func testRotatedPortraitTrackIsUprightBeforeCropping() throws {
        // A sensor buffer stored landscape with a 90° track rotation is a portrait clip.
        let rotation = CGAffineTransform(rotationAngle: .pi / 2)
        let plan = try XCTUnwrap(
            VideoCrop.plan(
                naturalSize: CGSize(width: 1920, height: 1440), preferredTransform: rotation, aspect: 9.0 / 16,
                cropScale: 1))
        // Upright size is 1440 × 1920; a 9:16 frame fills the width.
        XCTAssertEqual(plan.renderSize.width, 1080)
        XCTAssertEqual(plan.renderSize.height, 1920)
        // Every source corner maps inside or around the render area consistently: the centre stays centred.
        let centre = CGPoint(x: 960, y: 720).applying(plan.transform)
        XCTAssertEqual(centre.x, 540, accuracy: 0.5)
        XCTAssertEqual(centre.y, 960, accuracy: 0.5)
    }

    func testEvenDimensionsAndRejectedInputs() throws {
        let plan = try XCTUnwrap(
            VideoCrop.plan(
                naturalSize: CGSize(width: 1001, height: 999), preferredTransform: .identity, aspect: 1.85,
                cropScale: 0.97))
        XCTAssertEqual(Int(plan.renderSize.width) % 2, 0)
        XCTAssertEqual(Int(plan.renderSize.height) % 2, 0)
        XCTAssertNil(VideoCrop.plan(naturalSize: .zero, preferredTransform: .identity, aspect: 2, cropScale: 1))
        XCTAssertNil(
            VideoCrop.plan(
                naturalSize: CGSize(width: 100, height: 100), preferredTransform: .identity, aspect: 2, cropScale: 0))
    }
}
