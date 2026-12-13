@preconcurrency import AVFoundation
import CoreGraphics
import Foundation

// Crops a recorded clip to the marked cinema frame with the same geometry as
// stills: the largest rectangle of the frame aspect centred in the upright
// image, reduced by the full-screen crop scale. Rotation stays a track
// transform from AVFoundation; the composition applies it once, then crops.
enum VideoCrop {
    struct Plan: Equatable {
        let renderSize: CGSize
        let transform: CGAffineTransform
    }

    static func plan(naturalSize: CGSize, preferredTransform: CGAffineTransform, aspect: Double, cropScale: Double)
        -> Plan?
    {
        guard naturalSize.width > 0, naturalSize.height > 0, aspect.isFinite, aspect > 0, cropScale > 0,
            cropScale <= 1
        else { return nil }
        // Upright frame: the natural rectangle after the track's rotation.
        let rotated = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let upright = preferredTransform.concatenating(
            CGAffineTransform(translationX: -rotated.minX, y: -rotated.minY))
        let w = rotated.width
        let h = rotated.height
        var cropWidth = min(w, h * aspect) * cropScale
        var cropHeight = cropWidth / aspect
        // H.264/HEVC need even dimensions.
        cropWidth = (cropWidth / 2).rounded(.down) * 2
        cropHeight = (cropHeight / 2).rounded(.down) * 2
        guard cropWidth >= 2, cropHeight >= 2 else { return nil }
        let x = (w - cropWidth) / 2
        let y = (h - cropHeight) / 2
        return Plan(
            renderSize: CGSize(width: cropWidth, height: cropHeight),
            transform: upright.concatenating(CGAffineTransform(translationX: -x, y: -y)))
    }

    static func export(_ source: URL, aspect: Double, cropScale: Double) async throws -> URL {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let (size, transform, duration, rate) = try await track.load(
            .naturalSize, .preferredTransform, .timeRange, .nominalFrameRate)
        guard let plan = plan(naturalSize: size, preferredTransform: transform, aspect: aspect, cropScale: cropScale)
        else { throw CocoaError(.fileReadCorruptFile) }
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        layer.setTransform(plan.transform, at: .zero)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = duration
        instruction.layerInstructions = [layer]
        let composition = AVMutableVideoComposition()
        composition.renderSize = plan.renderSize
        composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(24, rate.rounded())))
        composition.instructions = [instruction]
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw CocoaError(.featureUnsupported)
        }
        session.videoComposition = composition
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        try await session.export(to: output, as: .mov)
        return output
    }

    // The first frame as JPEG, already cropped, for the Scout record and PDF.
    static func poster(_ url: URL) async throws -> Data {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        let (image, _) = try await generator.image(at: CMTime(seconds: 0.3, preferredTimescale: 600))
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}
