import CoreLocation
import ImageIO
import UIKit

struct CaptureInfo: Sendable {
    var cameraID: String
    var camera: String
    var lens: String
    var focal: Double
    var aspect: Double
    var squeeze: Double
    var width: Double
    var height: Double
    var date = Date()
    var latitude: Double?
    var longitude: Double?
    var heading: Double?
    var tilt: Double?
    var kind = MediaKind.viewfinder
    var reducer = 1.0
    var bar: String {
        var text =
            "\(camera) · \(lens)" + (focal > 0 ? " · \(focal.formatted()) mm" : "")
            + " · \(aspect.formatted(.number.precision(.fractionLength(2)))):1\n\(date.formatted(date:.abbreviated,time:.standard))"
        if squeeze > 1 { text += " · \(squeeze.formatted())×" }
        if reducer != 1 { text += " · " + String(format: "%.2f× reducer", reducer) }
        if focal > 0, width > 0, height > 0 {
            let a = FramingMath.aperture(width: width, height: height, squeeze: squeeze, aspect: aspect)
            text += String(
                format: " · H %.1f° V %.1f°", FramingMath.fov(sensor: a.0, focal: focal * reducer),
                FramingMath.fov(sensor: a.1, focal: focal * reducer))
        }
        if let latitude, let longitude {
            text +=
                " · \(latitude.formatted(.number.precision(.fractionLength(5)))), \(longitude.formatted(.number.precision(.fractionLength(5))))"
        }
        if let heading { text += " · H \(Int(heading))°" }
        if let tilt { text += " · T \(Int(tilt))°" }
        return text
    }
}
struct CapturedFrame: Identifiable {
    let id = UUID()
    let clean: Data
    let annotated: Data
    let info: CaptureInfo
}

enum FrameCapture {
    @MainActor static func render(
        _ data: Data, info: CaptureInfo, watermark: Bool, cropScale: Double = 1, expectPortrait: Bool? = nil
    ) -> CapturedFrame? {
        guard let sourceData = CGImageSourceCreateWithData(data as CFData, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                sourceData, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 3000,
                ] as CFDictionary)
        else { return nil }
        let image = UIImage(cgImage: thumbnail)
        let a = info.aspect
        guard a.isFinite, a > 0, cropScale.isFinite, cropScale > 0, cropScale <= 1, let pixels = image.cgImage else {
            return nil
        }
        // JPEG pixel dimensions exclude EXIF rotation. UIKit applies that rotation when drawing.
        let rotated = [.left, .leftMirrored, .right, .rightMirrored].contains(image.imageOrientation)
        let source = CGSize(
            width: rotated ? pixels.height : pixels.width,
            height: rotated ? pixels.width : pixels.height)
        // The crop scale was measured on screen. A photo in the other orientation would
        // receive a different frame under the same label, so reject it.
        if let expectPortrait, (source.height > source.width) != expectPortrait { return nil }
        // Work in pixels, not screen points: the default 3x renderer would allocate nine times
        // the memory. Bound both axes and never upscale the source when framing a portrait.
        let w = floor(min(2400, source.width * cropScale, source.height * a * cropScale, 3000 * a))
        guard w >= 1 else { return nil }
        let h = floor(w / a)
        guard h >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let cleanImage = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
            let scale = max(w / source.width, h / source.height) / cropScale
            let size = CGSize(width: source.width * scale, height: source.height * scale)
            image.draw(
                in: CGRect(x: (w - size.width) / 2, y: (h - size.height) / 2, width: size.width, height: size.height))
            if watermark { drawWatermark(width: w) }
        }
        let barHeight = max(100, w * 0.09)
        let annotated = UIGraphicsImageRenderer(size: CGSize(width: w, height: h + barHeight), format: format).image {
            context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: w, height: h + barHeight))
            cleanImage.draw(at: .zero)
            (info.bar as NSString).draw(
                in: CGRect(x: 24, y: h + 14, width: w - 48, height: barHeight - 20),
                withAttributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: max(14, w / 65), weight: .regular),
                    .foregroundColor: UIColor.white,
                ])
        }
        // The free clean frame has a watermark; clean means no metadata bar.
        guard let clean = cleanImage.jpegData(compressionQuality: 0.92),
            let annotatedData = annotated.jpegData(compressionQuality: 0.92)
        else { return nil }
        return CapturedFrame(clean: clean, annotated: annotatedData, info: info)
    }
    @MainActor private static func drawWatermark(width: Double) {
        ("DIRECTOR • FREE" as NSString).draw(
            at: CGPoint(x: 24, y: 24),
            withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: max(20, width / 50)),
                .foregroundColor: UIColor.white, .strokeColor: UIColor.black, .strokeWidth: -3,
            ])
    }
}
