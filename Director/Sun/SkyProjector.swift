import ARKit
import RealityKit
import SwiftUI

// What the overlay draws for one camera frame, already in screen points.
struct SkyOverlay {
    struct Track {
        let kind: SunTrack.Kind
        var segments: [[CGPoint]] = []
        // The rest of the 24-hour loop, below the horizon (selected day only).
        var night: [[CGPoint]] = []
        var markers: [(point: CGPoint, label: String)] = []
        var horizonEvents: [(point: CGPoint, label: String, rising: Bool)] = []
    }
    var tracks: [Track] = []
    var horizon: [[CGPoint]] = []
    var bearings: [(point: CGPoint, label: String)] = []
    var sun: CGPoint?
    var moon: CGPoint?
    // When the selected sun is off screen: degrees to turn (positive = right).
    var sunTurn: Double?
    var heading: Double?
}

// Projects sky directions through the live ARKit camera every frame. Drawing
// is 2D, so paths keep a constant on-screen width at any distance; the old
// 3D tubes were sub-pixel at 30 m and invisible.
@MainActor
final class SkyProjector: ObservableObject {
    @Published private(set) var overlay = SkyOverlay()
    @Published private(set) var status: String?
    weak var view: ARView?
    private var track: SunTrack?
    private var sun: SkyPosition?
    private var moon: SkyPosition?
    private var offset = 0.0
    private var visible: Set<SunTrack.Kind> = Set(SunTrack.Kind.allCases)
    private var formatter = DateFormatter()
    private var dayFormatter = DateFormatter()

    func configure(
        track: SunTrack, sun: SkyPosition, moon: SkyPosition, offset: Double, visible: Set<SunTrack.Kind>,
        timeZone: TimeZone
    ) {
        self.track = track
        self.sun = sun
        self.moon = moon
        self.offset = offset
        self.visible = visible
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("Hm")
        dayFormatter.timeZone = timeZone
        dayFormatter.setLocalizedDateFormatFromTemplate("MMMd")
        refresh()
    }

    func setStatus(_ state: ARCamera.TrackingState) {
        switch state {
        case .normal: status = nil
        case .notAvailable: status = String(localized: "Sky tracking is unavailable.")
        case .limited(.initializing), .limited(.relocalizing):
            status = String(localized: "Hold the iPhone up and move it slowly.")
        case .limited: status = String(localized: "Move away from metal and magnets, then wave the iPhone in a figure eight.")
        }
    }

    func refresh() {
        guard let view, let frame = view.session.currentFrame, let track, view.bounds.width > 0 else { return }
        let transform = frame.camera.transform
        let origin = SIMD3<Float>(transform.columns.3.x, transform.columns.3.y, transform.columns.3.z)
        let forward = -SIMD3<Double>(
            Double(transform.columns.2.x), Double(transform.columns.2.y), Double(transform.columns.2.z))
        let bounds = view.bounds.insetBy(dx: -view.bounds.width, dy: -view.bounds.height)
        // A point is drawn only in front of the lens and near the screen, so
        // long segments never wrap around behind the viewer.
        func project(_ azimuth: Double, _ elevation: Double) -> CGPoint? {
            let d = SkyDirection.vector(azimuth: azimuth, elevation: elevation, headingOffset: offset)
            guard simd_dot(d, forward) > 0.1 else { return nil }
            let world = origin + SIMD3<Float>(Float(d.x), Float(d.y), Float(d.z)) * 100
            guard let p = view.project(world), bounds.contains(p) else { return nil }
            return p
        }
        func segments(_ points: [(Double, Double)], minimumElevation: Double) -> [[CGPoint]] {
            var result: [[CGPoint]] = []
            var current: [CGPoint] = []
            for (az, el) in points {
                if el >= minimumElevation, let p = project(az, el) {
                    current.append(p)
                } else if !current.isEmpty {
                    if current.count > 1 { result.append(current) }
                    current = []
                }
            }
            if current.count > 1 { result.append(current) }
            return result
        }
        var next = SkyOverlay()
        for path in track.paths where visible.contains(path.kind) {
            var t = SkyOverlay.Track(kind: path.kind)
            t.segments = segments(path.samples.map { ($0.azimuth, $0.elevation) }, minimumElevation: SunTrack.horizon)
            if path.kind == .day {
                // Night samples, drawn dashed so the sun's full circle is visible.
                t.night = segments(
                    path.samples.map { ($0.azimuth, $0.elevation < SunTrack.horizon ? $0.elevation : -90) },
                    minimumElevation: -89)
            }
            // The selected day is labelled in full; the seasonal paths only name their
            // date at sunrise and sunset, so the sky does not fill with chips.
            for (event, rising) in [(path.sunrise, true), (path.sunset, false)] {
                guard let event, let p = project(event.azimuth, max(event.elevation, 0)) else { continue }
                let time = formatter.string(from: event.date)
                let label =
                    path.kind == .day
                    ? (rising ? String(localized: "Sunrise") : String(localized: "Sunset")) + " " + time
                    : dayFormatter.string(from: path.day) + " " + time
                t.horizonEvents.append((p, label, rising))
            }
            for hour in path.hours {
                guard let p = project(hour.azimuth, hour.elevation) else { continue }
                t.markers.append((p, path.kind == .day ? formatter.string(from: hour.date) : ""))
            }
            next.tracks.append(t)
        }
        next.horizon = segments(stride(from: 0.0, through: 360, by: 2).map { ($0, 0) }, minimumElevation: -1)
        for bearing in stride(from: 0, to: 360, by: 30) {
            if let p = project(Double(bearing), 0) { next.bearings.append((p, Self.bearingLabel(bearing))) }
        }
        if let sun {
            next.sun = project(sun.azimuth, sun.elevation)
            let heading = SkyDirection.heading(of: forward)
            next.heading = Astro.wrap(heading - offset)
            if next.sun == nil {
                next.sunTurn = SkyDirection.turn(fromHeading: heading, toAzimuth: sun.azimuth + offset)
            }
        }
        if let moon, moon.elevation > -0.833 { next.moon = project(moon.azimuth, moon.elevation) }
        overlay = next
    }

    nonisolated static func bearingLabel(_ degrees: Int) -> String {
        switch degrees {
        case 0: String(localized: "N")
        case 90: String(localized: "E")
        case 180: String(localized: "S")
        case 270: String(localized: "W")
        default: "\(degrees)°"
        }
    }
}

// Live camera aligned to gravity and true north.
struct SkyCamera: UIViewRepresentable {
    let projector: SkyProjector
    @MainActor final class Coordinator: NSObject, ARSessionDelegate {
        let projector: SkyProjector
        init(projector: SkyProjector) { self.projector = projector }
        nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
            // The default delegate queue is the main queue.
            MainActor.assumeIsolated { self.projector.refresh() }
        }
        nonisolated func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
            let state = camera.trackingState
            MainActor.assumeIsolated { self.projector.setStatus(state) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(projector: projector) }
    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField, .disablePersonOcclusion, .disableAREnvironmentLighting]
        view.session.delegate = context.coordinator
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravityAndHeading
        view.session.run(config)
        projector.view = view
        return view
    }
    func updateUIView(_ view: ARView, context: Context) {}
    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) { view.session.pause() }
}
