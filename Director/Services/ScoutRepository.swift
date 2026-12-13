import Foundation
import SwiftData

@MainActor enum ScoutRepository {
    static func save(_ frame: CapturedFrame, location: ScoutLocation?, context: ModelContext) throws -> ScoutMedia {
        var paths: [String] = []
        do {
            let clean = try LocalFiles.write(frame.clean, extension: "jpg")
            paths.append(clean)
            let annotated = try LocalFiles.write(frame.annotated, extension: "jpg")
            paths.append(annotated)
            let i = frame.info
            let media = ScoutMedia(kind: i.kind, cleanRelativePath: clean, capturedAt: i.date)
            media.annotatedRelativePath = annotated
            media.location = location
            media.latitude = i.latitude
            media.longitude = i.longitude
            media.heading = i.heading
            media.tilt = i.tilt
            media.cameraID = i.cameraID
            media.cameraName = i.camera
            media.lensName = i.lens
            media.sensorWidth = i.width > 0 ? i.width : nil
            media.sensorHeight = i.height > 0 ? i.height : nil
            media.focalLength = i.focal > 0 ? i.focal : nil
            media.aspectRatio = i.aspect
            media.anamorphicSqueeze = i.squeeze
            if let lat = i.latitude, let lon = i.longitude {
                let sun = Astro.sun(i.date, latitude: lat, longitude: lon)
                media.sunAzimuth = sun.azimuth
                media.sunElevation = sun.elevation
            }
            context.insert(media)
            try context.save()
            return media
        } catch {
            context.rollback()
            LocalFiles.remove(paths)
            throw error
        }
    }
    static func addLocation(
        name: String, latitude: Double?, longitude: Double?, project: ScoutProject?, isPro: Bool, context: ModelContext,
        address: String = "", timeZone: String = TimeZone.current.identifier
    ) throws -> ScoutLocation {
        guard
            FeatureAccess.canAddLocation(
                totalCount: try context.fetchCount(FetchDescriptor<ScoutLocation>()), isPro: isPro)
        else { throw ScoutError.limit }
        let location = ScoutLocation(name: name, project: project)
        location.latitude = latitude
        location.longitude = longitude
        location.address = address
        location.timeZoneIdentifier = timeZone
        context.insert(location)
        for kind in ChecklistKind.allCases {
            let item = ChecklistItem(kind: kind)
            item.location = location
            context.insert(item)
        }
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
        return location
    }
    static func delete(_ location: ScoutLocation, context: ModelContext) throws {
        let paths =
            location.media.flatMap { [$0.cleanRelativePath, $0.annotatedRelativePath].compactMap { $0 } }
            + location.voiceMemos.map(\.relativePath)
        let id = location.id
        context.delete(location)
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
        LocalFiles.remove(paths)
        ShotStore.shared.removeAll(for: id)
    }
}
enum ScoutError: LocalizedError {
    case limit
    var errorDescription: String? { String(localized: "The free location limit has been reached.") }
}
