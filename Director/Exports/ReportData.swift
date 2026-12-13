import Foundation
import MapKit
import UIKit

struct ReportMedia: Sendable {
    let path: String
    let caption: String
}
struct ReportLocation: Sendable {
    let name: String
    let address: String
    let status: String
    let notes: String
    let contacts: String
    let checklist: [String]
    let media: [ReportMedia]
    let latitude: Double?
    let longitude: Double?
    let shoot: Date?
    let timeZone: String
    let heading: Double?
    let mapData: Data?
    var shots: [String] = []
}
struct ReportIdentity: Sendable {
    let company: String
    let person: String
    let logo: Data?
    let isPro: Bool
    let title: String
    let crew: String
    let coverPath: String?
    var language: String = "en"
}

@MainActor enum ReportData {
    static func location(_ l: ScoutLocation, map: Data?, language: String = "en") -> ReportLocation {
        func text(_ key: String) -> String { AppText.get(key, language: language) }
        return
            ReportLocation(
                name: l.name, address: l.address,
                status:
                    "\(text(l.statusRaw.capitalized)) · \(l.rating)/5 · \(text(l.categoryRaw.capitalized)) · \(l.type)",
                notes: l.notes,
                contacts: [l.contactName, l.phone, l.owner].filter { !$0.isEmpty }.joined(separator: " · "),
                checklist: l.checklist.sorted { $0.kindRaw < $1.kindRaw }.map { item in
                    "\(item.isChecked ? "✓" : "□") \(text(ChecklistKind(rawValue:item.kindRaw)?.title ?? item.kindRaw)) · \(item.notes)\(item.measuredNoiseDBFS.map{" · \(Int($0)) dBFS"} ?? "")"
                },
                media: l.media.sorted { $0.capturedAt < $1.capturedAt }.map { m in
                    ReportMedia(
                        path: m.annotatedRelativePath ?? m.cleanRelativePath,
                        caption:
                            "\(m.captureTimeLabel) · \(m.cameraName ?? "Photo")\(m.heading.map{" · \(Int($0))°"} ?? "")"
                    )
                },
                latitude: l.latitude, longitude: l.longitude, shoot: l.plannedShoot, timeZone: l.timeZoneIdentifier,
                heading: l.shootingHeading, mapData: map,
                shots: ShotStore.shared.list(for: l.id).enumerated().map { index, shot in
                    let detail = [shot.framing, shot.notes].filter { !$0.isEmpty }.joined(separator: " · ")
                    return "\(shot.done ? "✓" : "□") \(index + 1). \(shot.title)" + (detail.isEmpty ? "" : " — \(detail)")
                })
    }
    static func map(latitude: Double, longitude: Double, date: Date, lines: Bool) async -> Data? {
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: 1000, height: 600)
        options.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.03))
        let snapshotter = MKMapSnapshotter(options: options)
        return await withCheckedContinuation { continuation in
            let waiter = SnapshotWaiter(snapshotter: snapshotter, continuation: continuation)
            snapshotter.start(with: .main) { snapshot, _ in
                let data = snapshot.map {
                    ReportMap.draw($0, latitude: latitude, longitude: longitude, date: date, lines: lines)
                }
                Task { @MainActor in waiter.finish(data) }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                waiter.finish(nil)
            }
        }
    }
}
@MainActor private final class SnapshotWaiter {
    let snapshotter: MKMapSnapshotter
    var continuation: CheckedContinuation<Data?, Never>?
    init(snapshotter: MKMapSnapshotter, continuation: CheckedContinuation<Data?, Never>) {
        self.snapshotter = snapshotter
        self.continuation = continuation
    }
    func finish(_ image: Data?) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: image)
        snapshotter.cancel()
    }
}

private enum ReportMap {
    static func draw(
        _ snapshot: MKMapSnapshotter.Snapshot, latitude: Double, longitude: Double, date: Date, lines: Bool
    ) -> Data {
        let size = snapshot.image.size
        let image = UIGraphicsImageRenderer(size: size).image { context in
            snapshot.image.draw(at: .zero)
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            let center = snapshot.point(for: coordinate)
            let cg = context.cgContext
            if lines {
                for (position, color) in [
                    (Astro.sun(date, latitude: latitude, longitude: longitude), UIColor.orange),
                    (Lunar.position(date, latitude: latitude, longitude: longitude), UIColor.blue),
                ] {
                    let point = snapshot.point(
                        for: SkyMap.destination(coordinate, bearing: position.azimuth, meters: 700))
                    cg.setStrokeColor(color.cgColor)
                    cg.setLineWidth(5)
                    cg.move(to: center)
                    cg.addLine(to: point)
                    cg.strokePath()
                }
            }
            cg.setFillColor(UIColor.black.cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
            cg.setStrokeColor(UIColor.white.cgColor)
            cg.setLineWidth(3)
            cg.strokeEllipse(in: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
        }
        return image.jpegData(compressionQuality: 0.85) ?? Data()
    }
}
