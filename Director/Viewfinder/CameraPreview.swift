import AVFoundation
import SwiftUI

// Lets SwiftUI convert a tap into AVFoundation's device coordinates using the
// preview layer itself, which accounts for rotation and video gravity.
@MainActor
final class PreviewBridge {
    fileprivate weak var view: CameraPreview.Preview?
    // The rotation the preview connection applies, reused by the look renderer.
    var previewAngle: CGFloat? { view?.preview.connection?.videoRotationAngle }
    func devicePoint(fromLayer point: CGPoint) -> CGPoint? {
        guard let view, view.bounds.contains(point) else { return nil }
        return view.preview.captureDevicePointConverted(fromLayerPoint: point)
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice?
    let rotationChanged: (CameraRotation?) -> Void
    var bridge: PreviewBridge?

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        private var coordinator: AVCaptureDevice.RotationCoordinator?
        private var observations: [NSKeyValueObservation] = []
        var rotationChanged: ((CameraRotation?) -> Void)?
        func configure(device: AVCaptureDevice?) {
            guard coordinator?.device?.uniqueID != device?.uniqueID else {
                applyPreviewRotation()
                return
            }
            observations = []
            coordinator = nil
            guard let device else {
                rotationChanged?(nil)
                return
            }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
            self.coordinator = coordinator
            let deviceID = device.uniqueID
            observations = [
                coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) {
                    [weak self] _, _ in
                    // Apple delivers these KVO observations on the main queue.
                    MainActor.assumeIsolated { self?.applyPreviewRotation() }
                },
                coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) {
                    [weak self] value, _ in
                    let reading = CameraRotation(
                        deviceID: deviceID,
                        captureAngle: value.videoRotationAngleForHorizonLevelCapture)
                    Task { @MainActor [weak self] in
                        guard let self, self.coordinator?.device?.uniqueID == deviceID else { return }
                        self.rotationChanged?(reading)
                    }
                },
            ]
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            applyPreviewRotation()
        }
        private func applyPreviewRotation() {
            guard window != nil, let coordinator, let connection = preview.connection else { return }
            let angle = CameraRotation.rightAngle(coordinator.videoRotationAngleForHorizonLevelPreview)
            if connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
                connection.videoRotationAngle = angle
            }
            if connection.isVideoStabilizationSupported { connection.preferredVideoStabilizationMode = .off }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
        }
    }
    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        view.preview.session = session
        // FrameGeometry owns the crop; no hidden aspect-fill crop here.
        view.preview.videoGravity = .resizeAspect
        view.rotationChanged = rotationChanged
        view.configure(device: device)
        bridge?.view = view
        return view
    }
    func updateUIView(_ view: Preview, context: Context) {
        view.rotationChanged = rotationChanged
        view.configure(device: device)
    }
}

extension UIInterfaceOrientation {
    var horizonBase: Double {
        switch self {
        case .landscapeRight: -90
        case .landscapeLeft: 90
        case .portraitUpsideDown: 180
        default: 0
        }
    }
}

// Read the interface orientation, not UIDevice's pose: a portrait-held phone can
// still present a landscape-only app. Face-up/down poses must not rotate captures.
struct CameraOrientationReader: UIViewRepresentable {
    let changed: (UIInterfaceOrientation) -> Void
    final class Observer: UIView {
        var changed: ((UIInterfaceOrientation) -> Void)?
        private var previous: UIInterfaceOrientation?
        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }
        private func report() {
            guard let value = window?.windowScene?.interfaceOrientation, value != .unknown, value != previous else {
                return
            }
            previous = value
            DispatchQueue.main.async { [weak self] in self?.changed?(value) }
        }
    }
    func makeUIView(context: Context) -> Observer {
        let view = Observer()
        view.changed = changed
        return view
    }
    func updateUIView(_ view: Observer, context: Context) { view.changed = changed }
}
