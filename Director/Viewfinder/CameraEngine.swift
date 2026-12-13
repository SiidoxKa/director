@preconcurrency import AVFoundation
import Combine
import UIKit

final class CameraEngine: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate,
    AVCaptureFileOutputRecordingDelegate, @unchecked Sendable
{
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput(), queue = DispatchQueue(label: "director.camera", qos: .userInitiated)
    private var device: AVCaptureDevice?
    private var profiles: [CameraFormat] = []
    private var wantsRunning = false
    private var desired: CameraRequest?
    private var configured: CameraRequest?
    private var captureMatches = false
    private var controls = ImageControls()
    // Reference clips: silent, at most three minutes, framed with the same crop as stills.
    private let movie = AVCaptureMovieFileOutput()
    private var recordingDone: (@MainActor @Sendable (URL?) -> Void)?
    @Published private(set) var recording = false
    private let lookOutput = AVCaptureVideoDataOutput()
    private let lookQueue = DispatchQueue(label: "director.look", qos: .userInitiated)
    private var completion: (@MainActor @Sendable (Data?) -> Void)?
    @Published private(set) var ready = false
    // True once any configuration succeeded. `ready` drops during every reconfigure
    // (rotation, lens change); the empty-state card keys off this so it never flashes.
    @Published private(set) var started = false
    @Published private(set) var activeDevice: AVCaptureDevice?
    @Published private(set) var warning: String?
    @Published private(set) var lensName = ""
    @Published private(set) var nativeAspect = 4.0 / 3
    @Published private(set) var appliedZoom = 1.0
    @Published private(set) var matchesTarget = false
    @Published private(set) var configuration: CameraRequest?

    func start() {
        queue.async { self.wantsRunning = true }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            if granted {
                self.queue.async {
                    guard self.wantsRunning else { return }
                    self.configure()
                    if !self.session.inputs.isEmpty, !self.session.isRunning { self.session.startRunning() }
                }
            } else {
                DispatchQueue.main.async { self.warning = "Camera access is off. Enable it in iPhone Settings." }
            }
        }
    }
    func stop() {
        queue.async {
            self.wantsRunning = false
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.ready = false }
        }
    }
    func update(_ request: CameraRequest) {
        DispatchQueue.main.async { self.ready = false }
        queue.async {
            self.desired = request
            self.configure()
        }
    }
    private func configure() {
        guard wantsRunning, AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
            let target = desired, completion == nil, recordingDone == nil
        else { return }
        if profiles.isEmpty {
            profiles = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
                mediaType: .video, position: .back
            ).devices.compactMap { CameraFormat.select(for: $0) }
        }
        let zooms = profiles.map { profile in
            FramingMath.zoom(
                phoneHorizontalFOV: FramingMath.calibrated(profile.horizontalFOV, scale: target.calibration),
                nativeAspect: profile.aspect,
                portrait: target.portrait, targetWidth: target.width, focal: target.focal, aspect: target.aspect)
                * FrameGeometry(
                    size: target.viewport,
                    nativeAspect: target.portrait ? 1 / profile.aspect : profile.aspect,
                    aspect: target.aspect
                ).cropScale
        }
        let index =
            (target.native ? profiles.firstIndex { $0.device.deviceType == .builtInWideAngleCamera } : nil)
            ?? FramingMath.bestLensIndex(zooms: zooms, maximums: profiles.map(\.maximumZoom))
        guard let index else {
            DispatchQueue.main.async { self.warning = "No back camera is available on this device." }
            return
        }
        let profile = profiles[index]
        do {
            if device?.uniqueID != profile.device.uniqueID || profile.device.activeFormat != profile.format {
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                let input = try AVCaptureDeviceInput(device: profile.device)
                for input in session.inputs { session.removeInput(input) }
                guard session.canAddInput(input) else { throw CocoaError(.featureUnsupported) }
                session.addInput(input)
                if !session.outputs.contains(output) {
                    guard session.canAddOutput(output) else { throw CocoaError(.featureUnsupported) }
                    session.addOutput(output)
                }
                session.sessionPreset = .inputPriority
                try profile.device.lockForConfiguration()
                profile.device.activeFormat = profile.format
                if profile.device.isGeometricDistortionCorrectionSupported {
                    profile.device.isGeometricDistortionCorrectionEnabled = true
                }
                profile.device.unlockForConfiguration()
                output.maxPhotoDimensions = profile.photoDimensions
                output.isContentAwareDistortionCorrectionEnabled = false
                device = profile.device
            }
            let d = profile.device
            try d.lockForConfiguration()
            let requested = target.native ? 1 : zooms[index]
            let maximum = min(profile.maximumZoom, Double(d.maxAvailableVideoZoomFactor))
            let applied = min(maximum, max(Double(d.minAvailableVideoZoomFactor), requested))
            d.videoZoomFactor = CGFloat(applied)
            d.unlockForConfiguration()
            // Stabilization can crop the image beyond the explicitly calculated zoom.
            if let c = output.connection(with: .video), c.isVideoStabilizationSupported {
                c.preferredVideoStabilizationMode = .off
            }
            applyControls()
            let matches = target.native || abs(requested - applied) < 0.00001
            configured = target
            captureMatches = matches
            DispatchQueue.main.async {
                self.activeDevice = d
                self.configuration = target
                self.ready = true
                self.started = true
                self.matchesTarget = matches
                self.nativeAspect = profile.aspect
                self.appliedZoom = applied
                self.lensName = d.localizedName
                self.warning =
                    matches
                    ? nil
                    : requested < 1
                        ? "This frame is wider than this iPhone can show. The widest available view is displayed."
                        : "This focal length exceeds the available digital crop."
            }
        } catch {
            configured = nil
            DispatchQueue.main.async {
                self.ready = false
                self.warning = "The camera could not be configured. Try another lens."
            }
        }
    }
    // Manual image controls act on the active physical lens and are re-applied
    // after every lens change. They never change zoom, so framing is unaffected.
    func setControls(_ value: ImageControls) {
        queue.async {
            self.controls = value
            self.applyControls()
        }
    }
    // Focus and meter at a point in AVFoundation's device space (0...1, landscape
    // sensor orientation), as converted by the preview layer.
    func focus(at point: CGPoint) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            defer { d.unlockForConfiguration() }
            if d.isFocusPointOfInterestSupported, d.isFocusModeSupported(.autoFocus) {
                d.focusPointOfInterest = point
                d.focusMode = self.controls.locked ? .autoFocus : .continuousAutoFocus
            }
            if d.isExposurePointOfInterestSupported, d.isExposureModeSupported(.continuousAutoExposure) {
                d.exposurePointOfInterest = point
                d.exposureMode = .continuousAutoExposure
            }
        }
    }
    private func applyControls() {
        guard let d = device, (try? d.lockForConfiguration()) != nil else { return }
        defer { d.unlockForConfiguration() }
        let bias = max(d.minExposureTargetBias, min(d.maxExposureTargetBias, controls.exposureBias))
        d.setExposureTargetBias(bias, completionHandler: nil)
        if let kelvin = controls.whiteBalance, d.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            var gains = d.deviceWhiteBalanceGains(for: .init(temperature: Float(kelvin), tint: 0))
            // Gains outside 1...max are rejected by AVFoundation.
            let maxGain = d.maxWhiteBalanceGain
            gains.redGain = min(maxGain, max(1, gains.redGain))
            gains.greenGain = min(maxGain, max(1, gains.greenGain))
            gains.blueGain = min(maxGain, max(1, gains.blueGain))
            d.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        } else if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            d.whiteBalanceMode = .continuousAutoWhiteBalance
        }
        if controls.locked {
            if d.isExposureModeSupported(.locked) { d.exposureMode = .locked }
            if d.isFocusModeSupported(.locked) { d.focusMode = .locked }
        } else {
            if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
            if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
        }
    }
    // A second, preview-only output feeding the look renderer. Attached only while
    // a look is active, so the default pipeline and framing stay untouched.
    func setLookFeed(_ feed: LookFeed?) {
        queue.async {
            let attached = self.session.outputs.contains(self.lookOutput)
            self.session.beginConfiguration()
            if let feed {
                if !attached, self.session.canAddOutput(self.lookOutput) {
                    self.lookOutput.alwaysDiscardsLateVideoFrames = true
                    self.session.addOutput(self.lookOutput)
                }
                self.lookOutput.setSampleBufferDelegate(feed, queue: self.lookQueue)
                if let c = self.lookOutput.connection(with: .video) {
                    if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
                    if c.isVideoMirroringSupported {
                        c.automaticallyAdjustsVideoMirroring = false
                        c.isVideoMirrored = false
                    }
                }
            } else if attached {
                self.lookOutput.setSampleBufferDelegate(nil, queue: nil)
                self.session.removeOutput(self.lookOutput)
            }
            self.session.commitConfiguration()
        }
    }
    func setVideoEnabled(_ enabled: Bool) {
        queue.async {
            let attached = self.session.outputs.contains(self.movie)
            guard attached != enabled, self.recordingDone == nil else { return }
            self.session.beginConfiguration()
            if enabled, self.session.canAddOutput(self.movie) {
                self.session.addOutput(self.movie)
                self.movie.maxRecordedDuration = CMTime(seconds: 180, preferredTimescale: 600)
                if let c = self.movie.connection(with: .video), c.isVideoStabilizationSupported {
                    // Stabilisation would crop beyond the calculated framing.
                    c.preferredVideoStabilizationMode = .off
                }
            } else if !enabled {
                self.session.removeOutput(self.movie)
            }
            self.session.commitConfiguration()
        }
    }
    func startRecording(
        request: CameraRequest, rotation: CameraRotation, completion: @escaping @MainActor @Sendable (URL?) -> Void
    ) {
        queue.async {
            guard self.recordingDone == nil, self.session.isRunning, self.session.outputs.contains(self.movie),
                self.configured == request, self.captureMatches, self.device?.uniqueID == rotation.deviceID,
                let connection = self.movie.connection(with: .video),
                connection.isVideoRotationAngleSupported(rotation.captureAngle)
            else {
                Task { @MainActor in completion(nil) }
                return
            }
            connection.videoRotationAngle = rotation.captureAngle
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            self.recordingDone = completion
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
            self.movie.startRecording(to: url, recordingDelegate: self)
            DispatchQueue.main.async { self.recording = true }
        }
    }
    func stopRecording() {
        queue.async { if self.movie.isRecording { self.movie.stopRecording() } }
    }
    func fileOutput(
        _ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection],
        error: Error?
    ) {
        // Reaching the duration limit reports an error but the file is complete.
        let finished =
            error == nil
            || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        queue.async {
            let done = self.recordingDone
            self.recordingDone = nil
            DispatchQueue.main.async { self.recording = false }
            Task { @MainActor in done?(finished ? outputFileURL : nil) }
            if self.desired != self.configured { self.configure() }
        }
    }
    func capture(
        request: CameraRequest, rotation: CameraRotation,
        completion: @escaping @MainActor @Sendable (Data?) -> Void
    ) {
        queue.async {
            guard self.completion == nil, self.session.isRunning, self.configured == request,
                self.desired == request, self.captureMatches, self.device?.uniqueID == rotation.deviceID
            else {
                Task { @MainActor in completion(nil) }
                return
            }
            guard let connection = self.output.connection(with: .video),
                connection.isVideoRotationAngleSupported(rotation.captureAngle)
            else {
                Task { @MainActor in completion(nil) }
                return
            }
            self.completion = completion
            connection.videoRotationAngle = rotation.captureAngle
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            let settings = AVCapturePhotoSettings()
            settings.flashMode = .off
            settings.maxPhotoDimensions = self.output.maxPhotoDimensions
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async {
            let callback = self.completion
            self.completion = nil
            Task { @MainActor in callback?(data) }
        }
    }
    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        queue.async {
            if error != nil {
                let callback = self.completion
                self.completion = nil
                Task { @MainActor in callback?(nil) }
            }
            // An interface rotation may have queued a new crop while this
            // photo was in flight. Apply it once AVFoundation finishes capture.
            if self.desired != self.configured { self.configure() }
        }
    }
}

struct ImageControls: Equatable, Sendable {
    // Preview look ID (see ViewfinderLook); colour only, never geometry.
    var look = ViewfinderLook.natural.id
    var exposureBias: Float = 0
    // Kelvin; nil keeps automatic white balance.
    var whiteBalance: Double?
    // Holds exposure and focus where they are.
    var locked = false
}
