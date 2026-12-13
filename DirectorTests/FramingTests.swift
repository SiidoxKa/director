import ImageIO
import UIKit
import XCTest

@testable import Director

final class FramingTests: XCTestCase {
    func testSensorSizeChangesTheAngleWithoutChangingLensMillimetres() {
        // 50 mm on full frame and Super 35 are different angles; no 35 mm
        // equivalent conversion belongs in the user's selected focal length.
        XCTAssertEqual(FramingMath.fov(sensor: 36, focal: 50), 39.597752709, accuracy: 1e-8)
        XCTAssertEqual(FramingMath.fov(sensor: 27.99, focal: 50), 31.274, accuracy: 0.002)
        XCTAssertEqual(FramingMath.fov(sensor: 36, focal: 25), 71.5077745, accuracy: 1e-7)
    }
    func testDistortionCorrectedAngleProducesTheRightZoom() {
        let corrected = FramingMath.zoom(
            phoneHorizontalFOV: 70, nativeAspect: 4.0 / 3,
            portrait: false, targetWidth: 36, focal: 50, aspect: 16.0 / 9)
        XCTAssertEqual(corrected, 1.945020939, accuracy: 1e-8)
        let uncorrected = FramingMath.zoom(
            phoneHorizontalFOV: 80, nativeAspect: 4.0 / 3,
            portrait: false, targetWidth: 36, focal: 50, aspect: 16.0 / 9)
        XCTAssertGreaterThan(uncorrected, corrected)
        // Using the uncorrected angle on corrected output visibly overcrops.
        XCTAssertLessThan(
            FramingMath.achievedFOV(
                phoneHorizontalFOV: 70, nativeAspect: 4.0 / 3,
                portrait: false, aspect: 16.0 / 9, zoom: uncorrected), 35)
    }
    func testPhotoAndPreviewCropRecoverBothTargetAngles() {
        for phoneAspect in [4.0 / 3, 16.0 / 9] {
            for portrait in [false, true] {
                for aspect in [1.33, 16.0 / 9, 2.39, 9.0 / 16] {
                    for squeeze in [1.0, 1.3, 1.8, 2.0] {
                        let a = FramingMath.aperture(width: 35.6, height: 23.8, squeeze: squeeze, aspect: aspect)
                        for focal in [14.0, 35, 50, 135] {
                            let zoom = FramingMath.zoom(
                                phoneHorizontalFOV: 100, nativeAspect: phoneAspect,
                                portrait: portrait, targetWidth: a.0, focal: focal, aspect: aspect)
                            let angle = FramingMath.achievedFOV(
                                phoneHorizontalFOV: 100, nativeAspect: phoneAspect,
                                portrait: portrait, aspect: aspect, zoom: zoom)
                            XCTAssertEqual(angle, FramingMath.fov(sensor: a.0, focal: focal), accuracy: 1e-9)
                            let vertical = Astro.deg(2 * atan(tan(Astro.rad(angle / 2)) / aspect))
                            XCTAssertEqual(vertical, FramingMath.fov(sensor: a.1, focal: focal), accuracy: 1e-9)
                        }
                    }
                }
            }
        }
    }
    func testPhysicalLensChoiceAndUnavailableFraming() {
        // Prefer telephoto optical coverage to a large digital crop of wide.
        XCTAssertEqual(FramingMath.bestLensIndex(zooms: [8, 4, 1.2], maximums: [16, 16, 16]), 2)
        // A target wider than ultra-wide must show ultra-wide, never wide/tele.
        XCTAssertEqual(FramingMath.bestLensIndex(zooms: [0.8, 0.4, 0.1], maximums: [16, 16, 16]), 0)
        // When tele is too narrow, switch to wide rather than undercrop tele.
        XCTAssertEqual(FramingMath.bestLensIndex(zooms: [3, 1.5, 0.6], maximums: [16, 16, 16]), 1)
        XCTAssertEqual(FramingMath.bestLensIndex(zooms: [100, 50, 20], maximums: [16, 16, 16]), 2)
        XCTAssertNil(FramingMath.bestLensIndex(zooms: [], maximums: []))
        XCTAssertNil(FramingMath.bestLensIndex(zooms: [.nan], maximums: [16]))
    }
    func testFullScreenGeometryFillsCanvasAndMarksExactOutputAspect() {
        let layout = FrameGeometry(size: CGSize(width: 852, height: 393), nativeAspect: 4.0 / 3, aspect: 16.0 / 9)
        XCTAssertEqual(layout.preview.width, 852)
        XCTAssertEqual(layout.preview.height, 639)
        XCTAssertEqual(layout.frame.width, 698.666666667, accuracy: 1e-8)
        XCTAssertEqual(layout.frame.height, 393)
        XCTAssertEqual(layout.cropScale, 0.8200312989045383, accuracy: 1e-9)
        XCTAssertEqual(layout.frame.midX, 426)
        XCTAssertEqual(layout.frame.midY, 196.5)
    }
    func testFullScreenCropCompensationPreservesLensAngleAcrossCanvasSizes() {
        for size in [
            CGSize(width: 852, height: 393), CGSize(width: 1024, height: 768), CGSize(width: 393, height: 852),
        ] {
            for native in [4.0 / 3, 16.0 / 9, 3.0 / 4] {
                for aspect in [1.33, 16.0 / 9, 2.39, 9.0 / 16] {
                    let layout = FrameGeometry(size: size, nativeAspect: native, aspect: aspect)
                    XCTAssertGreaterThanOrEqual(layout.preview.width, size.width)
                    XCTAssertGreaterThanOrEqual(layout.preview.height, size.height)
                    XCTAssertLessThanOrEqual(layout.frame.width, size.width)
                    XCTAssertLessThanOrEqual(layout.frame.height, size.height)
                    XCTAssertEqual(layout.frame.width / layout.frame.height, aspect, accuracy: 1e-12)
                    let requested = FramingMath.zoom(
                        phoneHorizontalFOV: 100, nativeAspect: native,
                        portrait: false, targetWidth: 36, focal: 50, aspect: aspect)
                    let hardwareZoom = requested * layout.cropScale
                    // Independent screen-ray calculation: the marked width is a
                    // fraction of the displayed native sensor width. Recover its
                    // angle directly from pixel geometry and the physical zoom.
                    let recovered =
                        2
                        * atan(
                            tan(100 * .pi / 360)
                                * layout.frame.width / layout.preview.width / hardwareZoom) * 180 / .pi
                    XCTAssertEqual(recovered, 39.597752709, accuracy: 1e-8)
                }
            }
        }
        XCTAssertEqual(FrameGeometry(size: .zero, nativeAspect: 4.0 / 3, aspect: 16.0 / 9).cropScale, 1)
    }
    @MainActor func testPhotoAppliesTheSameExtraCropAsTheFullScreenFrame() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 450), format: format).image { c in
            UIColor.green.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 600, height: 450))
            UIColor.red.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 140, height: 450))
            c.fill(CGRect(x: 460, y: 0, width: 140, height: 450))
        }
        let data = try XCTUnwrap(image.pngData())
        let info = CaptureInfo(
            cameraID: "test", camera: "Test", lens: "Test", focal: 50,
            aspect: 16.0 / 9, squeeze: 1, width: 36, height: 24)
        let frame = try XCTUnwrap(FrameCapture.render(data, info: info, watermark: false, cropScale: 0.5))
        let pixels = try XCTUnwrap(UIImage(data: frame.clean)?.cgImage)
        XCTAssertEqual(pixels.width, 300)
        XCTAssertEqual(pixels.height, 168)
        for x in [4, pixels.width - 5] {
            let sample = try XCTUnwrap(pixels.cropping(to: CGRect(x: x, y: 80, width: 1, height: 1)))
            var rgba = [UInt8](repeating: 0, count: 4)
            let ctx = try XCTUnwrap(
                CGContext(
                    data: &rgba, width: 1, height: 1, bitsPerComponent: 8,
                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertGreaterThan(Int(rgba[1]) - Int(rgba[0]), 150, "Red surround must be outside saved composition")
        }
        XCTAssertNil(FrameCapture.render(data, info: info, watermark: false, cropScale: 0))
        XCTAssertNil(FrameCapture.render(data, info: info, watermark: false, cropScale: .nan))
    }

    func testNativeCameraRotationReadingsArePreservedAcrossSensorMounts() {
        // The same handset pose can produce a different angle on another sensor.
        // We preserve Apple's value instead of imposing one interface mapping.
        XCTAssertEqual(CameraRotation(deviceID: "wide", captureAngle: 180)?.captureAngle, 180)
        XCTAssertEqual(CameraRotation(deviceID: "tele", captureAngle: 0)?.captureAngle, 0)
        XCTAssertNotEqual(
            CameraRotation(deviceID: "wide", captureAngle: 180), CameraRotation(deviceID: "tele", captureAngle: 180))
        for (input, expected) in [(-90.0, 270.0), (-1, 0), (89, 90), (179, 180), (269, 270), (359, 0), (450, 90)] {
            XCTAssertEqual(CameraRotation.rightAngle(input), expected)
        }
        XCTAssertNil(CameraRotation(deviceID: "", captureAngle: 0))
        XCTAssertNil(CameraRotation(deviceID: "wide", captureAngle: .nan))
    }

    func testCaptureReadingOrientationIsComparedWithTheOnScreenFrame() throws {
        // Rear iPhone buffers are landscape; only a quarter turn yields a portrait photo.
        let landscapeBuffer = 4.0 / 3
        XCTAssertTrue(
            try XCTUnwrap(CameraRotation(deviceID: "wide", captureAngle: 90)).producesPortrait(
                bufferAspect: landscapeBuffer))
        XCTAssertTrue(
            try XCTUnwrap(CameraRotation(deviceID: "wide", captureAngle: 270)).producesPortrait(
                bufferAspect: landscapeBuffer))
        XCTAssertFalse(
            try XCTUnwrap(CameraRotation(deviceID: "wide", captureAngle: 0)).producesPortrait(
                bufferAspect: landscapeBuffer))
        XCTAssertFalse(
            try XCTUnwrap(CameraRotation(deviceID: "wide", captureAngle: 180)).producesPortrait(
                bufferAspect: landscapeBuffer))
        XCTAssertTrue(
            try XCTUnwrap(CameraRotation(deviceID: "wide", captureAngle: 0)).producesPortrait(bufferAspect: 3.0 / 4))
    }

    @MainActor func testPhotoInTheOtherOrientationThanTheScreenIsRejected() throws {
        // Portrait Orientation Lock: the screen frame is portrait while gravity yields a landscape photo.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format).image { c in
            UIColor.gray.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        let data = try XCTUnwrap(image.pngData())
        let info = CaptureInfo(
            cameraID: "test", camera: "Test", lens: "Test", focal: 50, aspect: 9.0 / 16, squeeze: 1, width: 36,
            height: 24)
        XCTAssertNil(FrameCapture.render(data, info: info, watermark: false, expectPortrait: true))
        XCTAssertNotNil(FrameCapture.render(data, info: info, watermark: false, expectPortrait: false))
    }

    func testUnknownCoordinatesHaveNoDistance() throws {
        XCTAssertNil(ScoutDistance.meters(from: nil, 2.35, to: 48.86, 2.35))
        XCTAssertNil(ScoutDistance.meters(from: 48.86, 2.35, to: nil, nil))
        // One degree of latitude is about 111 km on Apple's ellipsoid model.
        let meters = try XCTUnwrap(ScoutDistance.meters(from: 48, 2, to: 49, 2))
        XCTAssertEqual(meters, 111_200, accuracy: 300)
    }

    @MainActor func testCapturedJPEGOrientationIsAppliedOnceForBothLandscapeDirections() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format).image { c in
            UIColor.red.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 400, height: 150))
            UIColor.blue.setFill()
            c.fill(CGRect(x: 0, y: 150, width: 400, height: 150))
        }
        let info = CaptureInfo(
            cameraID: "fixture", camera: "Fixture", lens: "Fixture", focal: 50,
            aspect: 4.0 / 3, squeeze: 1, width: 36, height: 27)
        for orientation in [1, 3] {
            let data = NSMutableData()
            let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
            CGImageDestinationAddImage(
                destination, try XCTUnwrap(source.cgImage), [kCGImagePropertyOrientation: orientation] as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
            let frame = try XCTUnwrap(FrameCapture.render(data as Data, info: info, watermark: false))
            let image = try XCTUnwrap(UIImage(data: frame.clean))
            XCTAssertEqual(image.imageOrientation, .up)
            let pixels = try XCTUnwrap(image.cgImage)
            XCTAssertEqual(pixels.width, 400)
            XCTAssertEqual(pixels.height, 300)
            let sample = try XCTUnwrap(pixels.cropping(to: CGRect(x: 200, y: 10, width: 1, height: 1)))
            var rgba = [UInt8](repeating: 0, count: 4)
            let ctx = try XCTUnwrap(
                CGContext(
                    data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertGreaterThan(orientation == 1 ? Int(rgba[0]) - Int(rgba[2]) : Int(rgba[2]) - Int(rgba[0]), 150)
        }
    }

    func testCalibrationScalesTheFieldOfViewInTangentSpace() {
        XCTAssertEqual(FramingMath.calibrated(70, scale: 1), 70, accuracy: 1e-9)
        // +1% on the half-angle tangent, not on degrees.
        let wider = FramingMath.calibrated(70, scale: 1.01)
        XCTAssertEqual(tan(Astro.rad(wider / 2)), tan(Astro.rad(35)) * 1.01, accuracy: 1e-12)
        XCTAssertGreaterThan(wider, 70)
        XCTAssertLessThan(FramingMath.calibrated(70, scale: 0.99), 70)
    }

    func testReducerAndFieldOfViewAppearInTheInfoBar() {
        var info = CaptureInfo(
            cameraID: "sony-fx3", camera: "Sony FX3", lens: "Spherical primes", focal: 50, aspect: 16.0 / 9, squeeze: 1,
            width: 35.6, height: 20.025)
        XCTAssertTrue(info.bar.contains("H 39.2° V 22.6°"), info.bar)
        info.reducer = 0.71
        XCTAssertTrue(info.bar.contains("0.71× reducer"), info.bar)
        // 50 mm through a 0.71× reducer forms a 35.5 mm image: a wider angle.
        XCTAssertTrue(info.bar.contains("H 53.3°"), info.bar)
        var setup = CameraSetup()
        setup.focal = 50
        setup.reducer = 0.71
        XCTAssertEqual(setup.effectiveFocal, 35.5, accuracy: 1e-9)
    }
}
