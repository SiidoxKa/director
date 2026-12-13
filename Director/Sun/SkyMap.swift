import MapKit
import SwiftUI

struct SkyMap: View {
    let latitude: Double
    let longitude: Double
    let date: Date
    let timeZone: TimeZone
    var lines = true
    var onPin: ((CLLocationCoordinate2D) -> Void)? = nil
    @State private var position: MapCameraPosition = .automatic
    var body: some View {
        let center = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let sun = Astro.sun(date, latitude: latitude, longitude: longitude)
        let moon = Lunar.position(date, latitude: latitude, longitude: longitude)
        MapReader { proxy in
            Map(position: $position) {
                Annotation("Selected location", coordinate: center) {
                    Image(systemName: "mappin.circle.fill").font(.title).foregroundStyle(.white, .black)
                }
                if lines {
                    MapPolyline(coordinates: [center, Self.destination(center, bearing: sun.azimuth, meters: 800)])
                        .stroke(.orange, lineWidth: 4)
                    MapPolyline(coordinates: [center, Self.destination(center, bearing: moon.azimuth, meters: 650)])
                        .stroke(.cyan, lineWidth: 3)
                    let plan = DayPlanCache.plan(
                        date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
                    ForEach(plan.sunEvents.filter { $0.name == "Sunrise" || $0.name == "Sunset" }) { event in
                        MapPolyline(coordinates: [
                            center,
                            Self.destination(
                                center,
                                bearing: Astro.sun(event.date, latitude: latitude, longitude: longitude).azimuth,
                                meters: 1000),
                        ]).stroke(.yellow, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    }
                    ForEach(plan.moonEvents) { event in
                        MapPolyline(coordinates: [
                            center,
                            Self.destination(
                                center,
                                bearing: Lunar.position(event.date, latitude: latitude, longitude: longitude).azimuth,
                                meters: 750),
                        ]).stroke(.cyan, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    }
                }
            }.mapStyle(.standard(elevation: .flat))
                .onTapGesture { point in if let coordinate = proxy.convert(point, from: .local) { onPin?(coordinate) } }
        }.onChange(of: latitude) { _, _ in recenter() }.onChange(of: longitude) { _, _ in recenter() }.onAppear {
            recenter()
        }
        .accessibilityLabel("Location map with sun and moon directions")
    }
    private func recenter() {
        position = .region(
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)))
    }
    nonisolated static func destination(_ start: CLLocationCoordinate2D, bearing: Double, meters: Double)
        -> CLLocationCoordinate2D
    {
        let angular = meters / 6_371_000
        let phi = Astro.rad(start.latitude)
        let lambda = Astro.rad(start.longitude)
        let theta = Astro.rad(bearing)
        let latitude = asin(sin(phi) * cos(angular) + cos(phi) * sin(angular) * cos(theta))
        let longitude = lambda + atan2(sin(theta) * sin(angular) * cos(phi), cos(angular) - sin(phi) * sin(latitude))
        return CLLocationCoordinate2D(
            latitude: Astro.deg(latitude), longitude: Astro.wrap(Astro.deg(longitude) + 180) - 180)
    }
}
