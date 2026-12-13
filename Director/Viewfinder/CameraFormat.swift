@preconcurrency import AVFoundation

// A physical camera and a fixed format shared by preview and still capture.
// Do not calculate against activeFormat and then let the .photo preset change it.
struct CameraFormat {
    let device: AVCaptureDevice
    let format: AVCaptureDevice.Format
    let photoDimensions: CMVideoDimensions
    var aspect: Double {
        let d = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        return Double(d.width) / Double(d.height)
    }
    var horizontalFOV: Double {
        // Ultra-wide distortion correction changes the usable angle at zoom 1.
        Double(
            device.isGeometricDistortionCorrectionSupported
                ? format.geometricDistortionCorrectedVideoFieldOfView : format.videoFieldOfView)
    }
    var maximumZoom: Double { Double(format.videoMaxZoomFactor) }
    static func select(for device: AVCaptureDevice) -> Self? {
        let choices = device.formats.compactMap { format -> Self? in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            guard size.width >= 1280, size.width <= 4096, size.height > 0 else { return nil }
            let aspect = Double(size.width) / Double(size.height)
            // Matching photo/preview aspects avoid an unaccounted sensor crop.
            let sizes = format.supportedMaxPhotoDimensions.filter {
                abs(Double($0.width) / Double($0.height) - aspect) < 0.002
            }.sorted { Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height) }
            guard let photo = sizes.last(where: { Int64($0.width) * Int64($0.height) <= 13_000_000 }) ?? sizes.first
            else { return nil }
            return Self(device: device, format: format, photoDimensions: photo)
        }
        // Prefer the uncropped 4:3 capture area, then the largest preview format.
        return choices.max { a, b in
            let aFull = abs(a.aspect - 4.0 / 3) < 0.002
            let bFull = abs(b.aspect - 4.0 / 3) < 0.002
            if aFull != bFull { return !aFull }
            let x = CMVideoFormatDescriptionGetDimensions(a.format.formatDescription)
            let y = CMVideoFormatDescriptionGetDimensions(b.format.formatDescription)
            return Int64(x.width) * Int64(x.height) < Int64(y.width) * Int64(y.height)
        }
    }
}

struct CameraRequest: Equatable, Sendable {
    let width: Double
    let focal: Double
    let aspect: Double
    let portrait: Bool
    let native: Bool
    var viewport: CGSize = .zero
    var calibration = 1.0
}
