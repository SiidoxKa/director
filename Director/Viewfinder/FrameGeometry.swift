import Foundation

// The live feed fills the canvas. The marked composition fits inside it.
// Widen the physical feed by cropScale, then apply the same extra centre crop
// to the photo. Without this compensation, aspect-fill changes the selected mm.
struct FrameGeometry {
    let frame: CGRect
    let preview: CGSize
    let cropScale: Double

    init(size: CGSize, nativeAspect: Double, aspect: Double) {
        guard size.width > 0, size.height > 0, nativeAspect > 0, aspect > 0 else {
            frame = .zero
            preview = .zero
            cropScale = 1
            return
        }
        let width = max(size.width, size.height * nativeAspect)
        preview = CGSize(width: width, height: width / nativeAspect)
        let fw = min(size.width, size.height * aspect)
        frame = CGRect(
            x: (size.width - fw) / 2, y: (size.height - fw / aspect) / 2,
            width: fw, height: fw / aspect)
        cropScale = min(1, fw / min(preview.width, preview.height * aspect))
    }
}
