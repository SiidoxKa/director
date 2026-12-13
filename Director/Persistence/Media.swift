import Foundation
import SwiftData

enum MediaKind: String, Codable { case photo, viewfinder }

@Model
final class ScoutMedia {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    // Files stay in Application Support; relative paths survive sandbox relocation.
    var cleanRelativePath: String
    var annotatedRelativePath: String?
    var capturedAt: Date
    var latitude: Double?
    var longitude: Double?
    var heading: Double?
    var tilt: Double?
    var sunAzimuth: Double?
    var sunElevation: Double?
    var cameraID: String?
    var cameraName: String?
    var sensorWidth: Double?
    var sensorHeight: Double?
    var lensName: String?
    var focalLength: Double?
    var aspectRatio: Double?
    var anamorphicSqueeze: Double?
    var location: ScoutLocation?

    init(kind: MediaKind, cleanRelativePath: String, capturedAt: Date = Date()) {
        id = UUID()
        kindRaw = kind.rawValue
        self.cleanRelativePath = cleanRelativePath
        self.capturedAt = capturedAt
    }
}

@Model
final class VoiceMemo {
    @Attribute(.unique) var id: UUID
    var relativePath: String
    var duration: Double
    var recordedAt: Date
    var location: ScoutLocation?
    init(relativePath: String, duration: Double) {
        id = UUID()
        self.relativePath = relativePath
        self.duration = duration
        recordedAt = Date()
    }
}

extension ScoutMedia {
    var captureTimeLabel: String {
        capturedAt == .distantPast
            ? String(localized: "Capture time not recorded")
            : capturedAt.formatted(date: .abbreviated, time: .shortened)
    }
}
