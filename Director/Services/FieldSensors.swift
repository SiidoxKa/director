import Combine
import CoreLocation
import CoreMotion
import Foundation

@MainActor
final class FieldSensors: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var heading: Double?
    @Published var pitch: Double?
    @Published var roll: Double?
    @Published var message: String?
    private var active = false
    private var wantsHeading = true
    private let manager = CLLocationManager(), motion = CMMotionManager()
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }
    func start(motion useMotion: Bool = true, heading useHeading: Bool = true) {
        active = true
        wantsHeading = useHeading
        manager.requestWhenInUseAuthorization()
        updateAuthorization()
        guard useMotion, motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 0.15
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let pitch = asin(max(-1, min(1, data.gravity.z)))
            let roll = atan2(data.gravity.x, -data.gravity.y)
            Task { @MainActor [weak self] in
                self?.pitch = Astro.deg(pitch)
                self?.roll = Astro.deg(roll)
            }
        }
    }
    func stop() {
        active = false
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        motion.stopDeviceMotionUpdates()
    }
    private func updateAuthorization() {
        guard active else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.startUpdatingLocation()
            if wantsHeading && CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
            message = nil
        case .denied, .restricted: message = "Location access is off. Coordinates can be entered manually."
        default: break
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { updateAuthorization() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let fix = locations.last, fix.horizontalAccuracy >= 0, abs(fix.timestamp.timeIntervalSinceNow) < 120 {
            location = fix
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { return }
        // True north when available; never silently label magnetic north as true.
        heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : nil
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        message = "GPS is unavailable. Existing coordinates remain saved."
    }
}
