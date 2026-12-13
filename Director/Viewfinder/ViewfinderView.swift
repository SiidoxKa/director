import AVFoundation
import CoreLocation
import Photos
import SwiftData
import SwiftUI

struct ViewfinderView: View {
    let openPro: () -> Void
    var location: ScoutLocation? = nil
    var quick = false
    var openSettings: (() -> Void)? = nil
    var selectModule: ((DirectorTab) -> Void)? = nil
    var goHome: (() -> Void)? = nil
    @State private var captureRotation: CameraRotation?
    @State private var startingDefaults = ""
    @State private var canvasSize: CGSize = .zero
    @State private var controlsHidden = false
    @EnvironmentObject private var entitlement: EntitlementManager
    @EnvironmentObject private var store: DirectorStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var visible = false
    @State private var loaded = false
    // The camera opens in portrait and turns sideways. Its content stays hidden
    // until the landscape layout has settled, then fades in, so no half-rotated
    // frame or portrait layout ever shows.
    @State private var settled = false
    @State private var flashes = 0
    @State private var bridge = PreviewBridge()
    @State private var focusMark: CGPoint?
    @State private var focusTick = 0
    @State private var controls = ImageControls()
    @State private var showControls = false
    @State private var showKits = false
    @State private var videoMode = false
    @State private var lookFeed = LookFeed()
    @State private var importingLUT = false
    @State private var recordingStart: Date?
    @ObservedObject private var kitStore = CameraKitStore.shared
    // Per-iPhone field-of-view correction measured against a known target (1 = factory).
    @AppStorage("director.fovCalibration") private var calibration = 1.0
    @Environment(\.modelContext) private var context
    @Environment(\.directorTheme) private var theme
    @StateObject private var camera = CameraEngine()
    @StateObject private var sensors = FieldSensors()
    @State private var setup = CameraSetup()
    @State private var options = false
    @State private var orientation: UIInterfaceOrientation = .portrait
    @State private var framingHelp = false
    @State private var busy = false
    @State private var showLibrary = false
    @State private var captured: ScoutMedia?
    @State private var error: String?
    @State private var clipNotice: ClipNotice?
    @State private var sharingClip: ShareFile?
    @State private var savedCount = 0
    @State private var cinema = true
    var body: some View {
        Group {
            switch CameraCatalog.result {
            case .success(let catalog):
                if quick && !entitlement.isPro {
                    ContentUnavailableView("Scout mode requires Pro", systemImage: "lock")
                } else {
                    content(catalog)
                }
            case .failure:
                ContentUnavailableView(
                    "Camera catalog unavailable", systemImage: "exclamationmark.triangle",
                    description: Text("The bundled camera file could not be read."))
            }
        }.background(Color.black.ignoresSafeArea()).foregroundStyle(theme.text)
            .alert("Capture failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
            .alert(
                "Video clip", isPresented: Binding(get: { clipNotice != nil }, set: { if !$0 { clipNotice = nil } }),
                presenting: clipNotice
            ) { notice in
                if let url = notice.unsaved {
                    Button("Share clip") { sharingClip = ShareFile(url: url) }
                    Button("Cancel", role: .cancel) {}
                } else {
                    Button("OK") {}
                }
            } message: {
                Text($0.message)
            }
            .sheet(item: $sharingClip) { ShareSheet(url: $0.url) }
            .sheet(item: $captured) { FrameReview(media: $0, openPro: openPro).directorAppearance() }
            .sheet(isPresented: $showLibrary) {
                NavigationStack { FrameLibrary(openPro: openPro) }.directorAppearance()
            }
            .onAppear { DirectorAppDelegate.setCameraActive(true) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && visible {
                    camera.start()
                    sensors.start()
                } else if phase != .active {
                    camera.stop()
                    sensors.stop()
                }
            }
            .onDisappear {
                // In landscape every sheet is presented full screen, which removes this view
                // while a sheet is up. Keep the camera, selection and landscape lock until
                // the viewfinder is really closed.
                guard !presenting else { return }
                visible = false
                if !quick { store.lastViewfinderSelection = (setup, startingDefaults) }
                camera.stop()
                sensors.stop()
                DirectorAppDelegate.setCameraActive(false)
            }
    }
    private func content(_ catalog: CameraCatalog) -> some View {
        let aperture = setup.aperture(catalog)
        return ZStack {
            ViewfinderStage(
                session: camera.session, device: camera.activeDevice, rotationChanged: { captureRotation = $0 },
                bridge: bridge, lookFeed: lookFeed, look: ViewfinderLook(id: controls.look), nativeAspect: displayNativeAspect, aspect: cinema ? setup.aspect : displayNativeAspect,
                setup: setup, ready: camera.started, roll: setup.level ? horizonRoll : nil,
                heading: sensors.heading, pitch: sensors.pitch
            )
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                canvasSize = $0
                // iPhone Duo's inner screen and iPad ignore the landscape lock: settle at any shape there.
                if !settled, $0.width > $0.height || sizeClass == .regular {
                    withAnimation(.smooth(duration: 0.5).delay(0.08)) { settled = true }
                }
            }
            .ignoresSafeArea()
            .gesture(
                DragGesture(minimumDistance: 35).onEnded { value in
                    if !locked && abs(value.translation.width) > abs(value.translation.height) {
                        changeLens(value.translation.width < 0 ? 1 : -1, catalog: catalog)
                    }
                }
            )
            .simultaneousGesture(SpatialTapGesture().onEnded { focus(at: $0.location) })
            .overlay(alignment: .topLeading) {
                if let focusMark {
                    FocusRing(trigger: focusTick).position(focusMark)
                }
            }
            if !controlsHidden {
                ViewfinderHUD(
                    cameraName: cinema
                        ? (setup.camera(catalog)?.name ?? String(localized: "Custom camera"))
                        : String(localized: "Scout photo"),
                    modeName: setup.mode(catalog)?.id ?? String(localized: "Custom camera"),
                    recordingArea: String(
                        format: "%.2f × %.2f mm", setup.mode(catalog)?.width ?? setup.customWidth,
                        setup.mode(catalog)?.height ?? setup.customHeight),
                    aspect: cinema ? setup.aspect : displayNativeAspect, focal: cinema ? setup.focal : 0,
                    horizontalAngle: FramingMath.fov(sensor: aperture.0, focal: setup.effectiveFocal),
                    verticalAngle: FramingMath.fov(sensor: aperture.1, focal: setup.effectiveFocal),
                    nominal: cinema && setup.camera(catalog)?.nominalDimensions == true,
                    warning: camera.warning ?? orientationWarning, heading: sensors.heading, pitch: sensors.pitch,
                    portrait: portraitLayout,
                    openOptions: { options = true }, openHelp: { framingHelp = true },
                    hideControls: {
                        Haptics.tap()
                        withAnimation(.smooth(duration: 0.3)) { controlsHidden = true }
                    },
                    openSettings: openSettings, selectModule: selectModule, goHome: goHome,
                    openControls: {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            showKits = false
                            showControls.toggle()
                        }
                    }, controlsActive: controls != ImageControls(),
                    openKits: cinema
                        ? {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                showControls = false
                                showKits.toggle()
                            }
                        } : nil
                )
                .disabled(locked)
                if portraitLayout {
                    VStack {
                        Spacer()
                        captureRail(catalog).padding(.bottom, 12)
                    }
                } else {
                    HStack {
                        Spacer()
                        captureRail(catalog).frame(width: 80)
                    }
                    .padding(.trailing, 12).padding(.vertical, 70)
                }
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        if quick {
                            Toggle("Cinema framing", isOn: $cinema).toggleStyle(.button)
                                .cameraControlSurface().disabled(locked)
                        }
                        if cinema {
                            ViewfinderLensLadder(focal: $setup.focal, lens: lens(catalog), disabled: locked)
                                .frame(maxWidth: 430)
                            if lens(catalog).isZoom {
                                let lengths = lens(catalog).focalLengths
                                Slider(value: $setup.focal, in: (lengths.min() ?? 16)...(lengths.max() ?? 200), step: 1)
                                    .accessibilityLabel("Zoom focal length").disabled(locked)
                                    .frame(maxWidth: 180).padding(12).cameraControlSurface()
                            }
                        }
                    }.padding(.bottom, portraitLayout ? 112 : 10).padding(.horizontal, 16)
                }
            } else {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            Haptics.tap()
                            withAnimation(.smooth(duration: 0.3)) { controlsHidden = false }
                        } label: {
                            Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                        }.accessibilityLabel("Show controls").accessibilityIdentifier("show-camera-controls")
                            .cameraControlSurface()
                    }
                    Spacer()
                }.padding(12)
            }
        }
        // Panels float above the HUD and lens strip so every control in them is tappable.
        .overlay(alignment: .bottomLeading) {
            ZStack(alignment: .bottomLeading) {
                if showKits {
                    CameraKitsPanel(
                        store: kitStore, setup: $setup, catalog: catalog, isPro: entitlement.isPro, openPro: openPro
                    ) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showKits = false }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96)))
                }
                if showControls {
                    ImageControlsPanel(
                        controls: $controls, importing: $importingLUT, isPro: entitlement.isPro, openPro: openPro
                    ) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showControls = false }
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96)))
                }
            }.padding(.leading, 16).padding(.bottom, 16)
        }
        .opacity(settled ? 1 : 0)
        .scaleEffect(settled ? 1 : 1.04)
        .task {
            // Never leave the camera hidden if the rotation is refused or slow.
            try? await Task.sleep(for: .seconds(1.2))
            if !settled { withAnimation(.smooth(duration: 0.4)) { settled = true } }
        }
        .overlay { ShutterFlash(trigger: flashes) }
        .statusBarHidden()
        .background(CameraOrientationReader { orientation = $0 })
        .sheet(isPresented: $framingHelp) {
            NavigationStack {
                Form {
                    Section("Framing accuracy") {
                        Text(
                            "Focal length is the cinema lens value on the selected recording area, not a 35 mm equivalent."
                        )
                        Text(
                            "Framing uses the iPhone’s distortion-corrected field of view, a fixed capture format and the same crop for preview and photo. Capture is disabled when the requested angle cannot be matched."
                        )
                        Text(
                            "This is a geometric framing reference. Real lenses can differ through focus breathing, distortion and manufacturing tolerances. Check critical framing against your production camera."
                        )
                    }.directorRows()
                    Section {
                        Stepper(value: $calibration, in: 0.95...1.05, step: 0.001) {
                            LabeledContent("Field of view", value: String(format: "%.1f%%", calibration * 100))
                                .monospacedDigit()
                        }.sensoryFeedback(.selection, trigger: calibration)
                        if calibration != 1 { Button("Reset calibration") { calibration = 1 } }
                    } header: {
                        Text("Calibration")
                    } footer: {
                        Text(
                            "Frame a distant target with your production camera and this iPhone at the same focal length. If the iPhone shows more than the camera, lower the value; if it shows less, raise it."
                        )
                    }.directorRows()
                    Section("Frame after desqueeze and aspect crop") {
                        let a = setup.aperture(catalog)
                        Text(
                            verbatim: String(
                                format: "%.2f × %.2f mm · H %.2f° · V %.2f°", a.0, a.1,
                                FramingMath.fov(sensor: a.0, focal: setup.effectiveFocal),
                                FramingMath.fov(sensor: a.1, focal: setup.effectiveFocal))
                        )
                        .font(.system(.body, design: .monospaced))
                        if let c = setup.camera(catalog) {
                            Text(LocalizedStringKey(c.sourceNote)).font(.footnote)
                            Link("Manufacturer source", destination: URL(string: c.source)!)
                        }
                    }.directorRows()
                }.directorList().navigationTitle("Framing accuracy").toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { framingHelp = false } }
                }
            }.directorAppearance()
        }
        .sheet(isPresented: $options) {
            CameraOptions(setup: $setup, catalog: catalog, openPro: openPro).directorAppearance()
        }
        .task {
            visible = true
            camera.start()
            sensors.start()
            // .task runs again when a full-screen sheet closes; load defaults only once
            // so choices made in Camera setup are not replaced by the remembered setup.
            guard !loaded else {
                updateCamera(catalog)
                return
            }
            loaded = true
            if let id = store.profile?.defaultCameraID {
                if id.hasPrefix("custom:"), entitlement.isPro {
                    let parts = id.split(separator: ":")
                    if parts.count == 3 {
                        setup.cameraID = "custom"
                        setup.customWidth = Double(parts[1]) ?? 36
                        setup.customHeight = Double(parts[2]) ?? 24
                    }
                } else {
                    setup.cameraID = FeatureAccess.allowsCamera(id, isPro: entitlement.isPro) ? id : "sony-fx3"
                }
            }
            if let id = store.profile?.defaultAspectID, FeatureAccess.allowsAspect(id, isPro: entitlement.isPro) {
                setup.aspectID = id
                if Double(id) != nil && !["1.33", "1.66", "1.85", "2.0", "2.39"].contains(id) {
                    setup.aspectID = "custom"
                    setup.customAspect = Double(id) ?? 2
                }
            }
            if !quick, let remembered = store.lastViewfinderSelection,
                remembered.defaults == defaultsKey,
                FeatureAccess.allowsCamera(remembered.setup.cameraID, isPro: entitlement.isPro),
                FeatureAccess.allowsLensSet(remembered.setup.lensID, isPro: entitlement.isPro),
                FeatureAccess.allowsAspect(remembered.setup.aspectID, isPro: entitlement.isPro),
                entitlement.isPro || (remembered.setup.squeeze == 1 && remembered.setup.reducer == 1)
            {
                setup = remembered.setup
            }
            startingDefaults = defaultsKey
            cinema = !quick
            updateCamera(catalog)
        }
        .onChange(of: setup) { _, _ in updateCamera(catalog) }
        .onChange(of: controls) { _, value in camera.setControls(value) }
        .onChange(of: controls.look) { _, id in
            camera.setLookFeed(ViewfinderLook(id: id) == .natural ? nil : lookFeed)
        }
        .onChange(of: cinema) { _, _ in updateCamera(catalog) }
        .onChange(of: entitlement.isPro) { _, pro in
            if !pro {
                setup = CameraSetup()
                updateCamera(catalog)
            }
        }
        .onChange(of: orientation) { _, _ in updateCamera(catalog) }
        .onChange(of: canvasSize) { _, _ in updateCamera(catalog) }
        .onChange(of: calibration) { _, _ in updateCamera(catalog) }
    }
    // Converts a tap on the stage to the preview layer, then to AVFoundation's device space.
    private func focus(at location: CGPoint) {
        let layout = FrameGeometry(
            size: canvasSize, nativeAspect: displayNativeAspect, aspect: cinema ? setup.aspect : displayNativeAspect)
        let origin = CGPoint(
            x: (canvasSize.width - layout.preview.width) / 2, y: (canvasSize.height - layout.preview.height) / 2)
        guard camera.started,
            let point = bridge.devicePoint(fromLayer: CGPoint(x: location.x - origin.x, y: location.y - origin.y))
        else { return }
        camera.focus(at: point)
        Haptics.lock()
        focusMark = location
        focusTick += 1
    }
    // Framing controls freeze while a frame is processed or a clip is recording.
    private var locked: Bool { busy || recordingStart != nil }
    private var presenting: Bool {
        options || framingHelp || showLibrary || captured != nil || importingLUT || sharingClip != nil
    }
    private var defaultsKey: String {
        "\(store.profile?.defaultCameraID ?? "")|\(store.profile?.defaultAspectID ?? "")"
    }
    private var portraitLayout: Bool {
        canvasSize == .zero ? orientation.isPortrait : canvasSize.height > canvasSize.width
    }
    private var rotationMatchesDevice: Bool {
        captureRotation != nil && captureRotation?.deviceID == camera.activeDevice?.uniqueID
    }
    private var rotationReady: Bool {
        guard rotationMatchesDevice, let captureRotation else { return false }
        return captureRotation.producesPortrait(bufferAspect: camera.nativeAspect) == orientation.isPortrait
    }
    private var orientationWarning: String? {
        guard camera.ready, rotationMatchesDevice, !rotationReady else { return nil }
        return String(localized: "Turn the iPhone sideways to match the screen.")
    }
    private var displayNativeAspect: Double { orientation.isPortrait ? 1 / camera.nativeAspect : camera.nativeAspect }
    private var horizonRoll: Double? {
        guard let raw = sensors.roll else { return nil }
        return Astro.wrap(raw - orientation.horizonBase + 180) - 180
    }
    private func lens(_ c: CameraCatalog) -> LensSet {
        c.lensSets.first { $0.id == setup.lensID } ?? c.lensSets[0]
    }
    private func request(_ c: CameraCatalog) -> CameraRequest {
        CameraRequest(
            width: setup.aperture(c).0, focal: setup.effectiveFocal, aspect: setup.aspect,
            portrait: orientation.isPortrait, native: !cinema, viewport: canvasSize, calibration: calibration)
    }
    private func updateCamera(_ c: CameraCatalog) { camera.update(request(c)) }
    private func captureRail(_ c: CameraCatalog) -> some View {
        ViewfinderCaptureControls(
            portrait: portraitLayout,
            enabled: camera.ready && rotationReady && camera.matchesTarget && camera.configuration == request(c),
            busy: busy, savedCount: savedCount, capture: { videoMode ? toggleRecording(c) : capture(c) },
            openLibrary: { showLibrary = true }, videoMode: videoMode, recordingStart: recordingStart,
            videoLocked: !entitlement.isPro, toggleVideo: cinema ? { toggleVideoMode() } : nil)
    }
    private func changeLens(_ delta: Int, catalog: CameraCatalog) {
        let lengths = (catalog.lensSets.first { $0.id == setup.lensID } ?? catalog.lensSets[0]).focalLengths
        let index =
            lengths.enumerated().min { abs($0.element - setup.focal) < abs($1.element - setup.focal) }?.offset ?? 0
        setup.focal = lengths[min(lengths.count - 1, max(0, index + delta))]
        Haptics.selection()
    }
    private func captureInfo(_ catalog: CameraCatalog) -> CaptureInfo {
        let m = setup.mode(catalog)
        let fix = sensors.location.flatMap { abs($0.timestamp.timeIntervalSinceNow) < 120 ? $0 : nil }
        var info = CaptureInfo(
            cameraID: setup.cameraID, camera: setup.camera(catalog)?.name ?? "Custom",
            lens: catalog.lensSets.first { $0.id == setup.lensID }?.name ?? "", focal: setup.focal,
            aspect: cinema ? setup.aspect : displayNativeAspect, squeeze: setup.squeeze,
            width: m?.width ?? setup.customWidth, height: m?.height ?? setup.customHeight,
            latitude: fix?.coordinate.latitude, longitude: fix?.coordinate.longitude, heading: sensors.heading,
            tilt: sensors.pitch, reducer: setup.reducer)
        if !cinema {
            info.kind = .photo
            info.camera = "iPhone"
            info.lens = camera.lensName
            info.focal = 0
            info.width = 0
            info.height = 0
            info.squeeze = 1
            info.reducer = 1
        }
        if cinema, setup.camera(catalog)?.nominalDimensions == true {
            info.camera += " · " + String(localized: "Nominal sensor area")
        }
        return info
    }
    private func capture(_ catalog: CameraCatalog) {
        guard let captureRotation, rotationReady else { return }
        busy = true
        Haptics.shutter()
        flashes += 1
        let info = captureInfo(catalog)
        let snapshot = info
        let watermarked = !entitlement.isPro
        let cropScale = FrameGeometry(size: canvasSize, nativeAspect: displayNativeAspect, aspect: info.aspect)
            .cropScale
        let portrait = orientation.isPortrait
        let look = ViewfinderLook(id: controls.look)
        camera.capture(request: request(catalog), rotation: captureRotation) { data in
            busy = false
            // A chosen look is baked into saved stills, matching what the screen showed.
            let graded = data.flatMap { look == .natural ? $0 : LookRenderer().jpeg($0, look: look) }
            guard let data = graded,
                let frame = FrameCapture.render(
                    data, info: snapshot, watermark: watermarked, cropScale: cropScale, expectPortrait: portrait)
            else {
                Haptics.error()
                error = String(localized: "The camera could not capture this frame.")
                return
            }
            do {
                let media = try ScoutRepository.save(frame, location: location, context: context)
                savedCount += 1
                Haptics.success()
                if !quick { captured = media }
            } catch { self.error = error.localizedDescription }
        }
    }

    // Video: record a silent reference clip, crop it to the marked frame like a
    // still, save the clip to Photos and its first frame to Scout.
    private func toggleVideoMode() {
        guard entitlement.isPro else {
            Haptics.warning()
            openPro()
            return
        }
        Haptics.selection()
        withAnimation(.snappy) { videoMode.toggle() }
        camera.setVideoEnabled(videoMode)
    }
    private func toggleRecording(_ catalog: CameraCatalog) {
        if recordingStart != nil {
            Haptics.shutter()
            camera.stopRecording()
            return
        }
        guard let captureRotation, rotationReady else { return }
        var info = captureInfo(catalog)
        info.camera += " · " + String(localized: "Video clip")
        let cropScale = FrameGeometry(size: canvasSize, nativeAspect: displayNativeAspect, aspect: info.aspect)
            .cropScale
        let portrait = orientation.isPortrait
        let watermarked = !entitlement.isPro
        Haptics.shutter()
        camera.startRecording(request: request(catalog), rotation: captureRotation) { url in
            recordingStart = nil
            guard let url else {
                Haptics.error()
                error = String(localized: "The camera could not record this clip.")
                return
            }
            busy = true
            Task {
                defer { busy = false }
                // If the crop fails, the uncropped recording is the clip to keep.
                let cropped = try? await VideoCrop.export(url, aspect: info.aspect, cropScale: cropScale)
                let clip = cropped ?? url
                // The clip goes to Photos before any frame work, so a frame failure cannot lose it.
                // No clip file is removed unless Photos confirmed the save.
                let savedToPhotos = await Self.saveClip(clip)
                // The Scout record keeps the first frame, cropped like a still when the clip is not.
                var frameSaved = false
                if let poster = try? await VideoCrop.poster(clip),
                    let frame = FrameCapture.render(
                        poster, info: info, watermark: watermarked, cropScale: cropped == nil ? cropScale : 1,
                        expectPortrait: portrait),
                    (try? ScoutRepository.save(frame, location: location, context: context)) != nil
                {
                    frameSaved = true
                    savedCount += 1
                }
                if savedToPhotos {
                    try? FileManager.default.removeItem(at: clip)
                    if cropped != nil { try? FileManager.default.removeItem(at: url) }
                }
                var lines: [String] = []
                if !savedToPhotos {
                    lines.append(
                        String(
                            localized:
                                "The clip could not be saved to Photos. Share it now to keep it, for example with Save to Files."
                        ))
                } else if cropped == nil {
                    lines.append(
                        String(
                            localized:
                                "The clip could not be cropped to the frame, so the full camera image is saved to Photos."
                        ))
                } else if !frameSaved {
                    lines.append(String(localized: "The clip is saved to Photos."))
                }
                if !frameSaved { lines.append(String(localized: "Its frame could not be added to Scout.")) }
                if lines.isEmpty {
                    Haptics.success()
                } else {
                    Haptics.error()
                    clipNotice = ClipNotice(
                        message: lines.joined(separator: " "), unsaved: savedToPhotos ? nil : clip)
                }
            }
        }
        recordingStart = Date()
    }
    // A clip problem to report; `unsaved` is a clip file Photos did not take, offered to share.
    private struct ClipNotice {
        let message: String
        let unsaved: URL?
    }
    private static func saveClip(_ url: URL) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            return true
        } catch { return false }
    }
}
