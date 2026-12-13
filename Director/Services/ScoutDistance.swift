import CoreLocation

// Great-circle distance between a capture and saved locations. Unknown coordinates
// stay unknown; they are never treated as 0°, 0°.
enum ScoutDistance {
    static let nearbyRadius = 2_000.0
    static func meters(from lat: Double?, _ lon: Double?, to otherLat: Double?, _ otherLon: Double?) -> Double? {
        guard let lat, let lon, let otherLat, let otherLon else { return nil }
        return CLLocation(latitude: lat, longitude: lon).distance(
            from: CLLocation(latitude: otherLat, longitude: otherLon))
    }
    static func label(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(
                .measurement(
                    width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }
}
