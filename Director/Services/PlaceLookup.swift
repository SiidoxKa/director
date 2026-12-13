import Foundation
import MapKit

struct FoundPlace: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let timeZone: TimeZone
}
@MainActor enum PlaceLookup {
    static func search(_ query: String) async throws -> [FoundPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.map { item in
            let coordinate: CLLocationCoordinate2D
            if #available(iOS 26, *) {
                coordinate = item.location.coordinate
            } else {
                coordinate = item.placemark.coordinate
            }
            return FoundPlace(
                name: item.name ?? query, address: item.name ?? query, latitude: coordinate.latitude,
                longitude: coordinate.longitude, timeZone: item.timeZone ?? .current)
        }
    }
    static func reverse(latitude: Double, longitude: Double) async -> (String, TimeZone)? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        if #available(iOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location),
                let item = try? await request.mapItems.first
            else { return nil }
            return (item.address?.fullAddress ?? item.name ?? "", item.timeZone ?? .current)
        } else {
            guard let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
            let address = [mark.name, mark.locality, mark.administrativeArea, mark.country].compactMap { $0 }.joined(
                separator: ", ")
            return (address, mark.timeZone ?? .current)
        }
    }
    // The place's own time zone, from the same reverse lookup; nil when offline or unknown
    // (at sea), so the caller keeps the zone it had rather than guessing this iPhone's.
    static func timeZone(latitude: Double, longitude: Double) async -> TimeZone? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        if #available(iOS 26, *) {
            guard let request = MKReverseGeocodingRequest(location: location) else { return nil }
            return try? await request.mapItems.first?.timeZone
        } else {
            return try? await CLGeocoder().reverseGeocodeLocation(location).first?.timeZone
        }
    }
    // The same lookup, given up after `limit` so a slow network cannot hold up a save:
    // nil then, as offline. A late answer is ignored.
    static func timeZone(latitude: Double, longitude: Double, within limit: Duration) async -> TimeZone? {
        let answered = Answered()
        return await withCheckedContinuation { continuation in
            let lookup = Task {
                let zone = await timeZone(latitude: latitude, longitude: longitude)
                if answered.claim() { continuation.resume(returning: zone) }
            }
            Task {
                try? await Task.sleep(for: limit)
                if answered.claim() {
                    lookup.cancel()
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    // Lets exactly one of the lookup and the timer resume the continuation.
    @MainActor private final class Answered {
        private var done = false
        func claim() -> Bool {
            defer { done = true }
            return !done
        }
    }
}

// Which clock Sun & Moon's times are in, with the offset actually used on the chosen
// day (daylight saving included), e.g. "GMT+1" or "GMT-3:30".
enum ZoneOffset {
    static func text(_ zone: TimeZone, at date: Date) -> String {
        let seconds = zone.secondsFromGMT(for: date)
        guard seconds != 0 else { return "GMT" }
        let hours = abs(seconds) / 3600
        let minutes = abs(seconds) % 3600 / 60
        let sign = seconds < 0 ? "-" : "+"
        return minutes == 0 ? "GMT\(sign)\(hours)" : "GMT\(sign)\(hours):" + String(format: "%02d", minutes)
    }
}
