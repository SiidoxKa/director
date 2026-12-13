@preconcurrency import AVFoundation
import CoreImage
import MetalKit
import SwiftUI

// Receives camera frames for the look preview and keeps only the newest one.
final class LookFeed: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var latest: CIImage?
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: buffer)
        lock.lock()
        latest = image
        lock.unlock()
    }
    func take() -> CIImage? {
        lock.lock()
        defer { lock.unlock() }
        return latest
    }
}

// Draws the graded frame in exactly the preview layer's rectangle: the same view
// frame, the preview connection's rotation and an aspect fit. It sits on top of
// the system preview only while a look other than Natural is chosen.
struct LookPreview: UIViewRepresentable {
    let feed: LookFeed
    let look: ViewfinderLook
    let bridge: PreviewBridge

    final class Coordinator: NSObject, MTKViewDelegate {
        let feed: LookFeed
        var look: ViewfinderLook
        let bridge: PreviewBridge
        let renderer = LookRenderer()
        let context: CIContext?
        let queue: MTLCommandQueue?
        init(feed: LookFeed, look: ViewfinderLook, bridge: PreviewBridge, device: MTLDevice?) {
            self.feed = feed
            self.look = look
            self.bridge = bridge
            context = device.map { CIContext(mtlDevice: $0) }
            queue = device?.makeCommandQueue()
        }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard let image = feed.take(), let context, let queue, let drawable = view.currentDrawable,
                let buffer = queue.makeCommandBuffer()
            else { return }
            // Rotate the sensor buffer the same way the preview connection does.
            let angle = MainActor.assumeIsolated { bridge.previewAngle } ?? 0
            let rotated = image.transformed(by: CGAffineTransform(rotationAngle: -angle * .pi / 180))
            let graded = renderer.apply(look, to: rotated)
            let target = view.drawableSize
            let extent = graded.extent
            let scale = min(target.width / extent.width, target.height / extent.height)
            let fitted = graded.transformed(
                by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY).scaledBy(x: scale, y: scale)
            )
            let offset = fitted.transformed(
                by: CGAffineTransform(
                    translationX: (target.width - extent.width * scale) / 2,
                    y: (target.height - extent.height * scale) / 2))
            context.render(
                offset, to: drawable.texture, commandBuffer: buffer,
                bounds: CGRect(origin: .zero, size: target), colorSpace: CGColorSpaceCreateDeviceRGB())
            buffer.present(drawable)
            buffer.commit()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(feed: feed, look: look, bridge: bridge, device: MTLCreateSystemDefaultDevice())
    }
    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.framebufferOnly = false
        view.preferredFramesPerSecond = 30
        view.isOpaque = true
        view.backgroundColor = .black
        view.delegate = context.coordinator
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) { context.coordinator.look = look }
}
