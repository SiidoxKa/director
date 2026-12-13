import Foundation
import ImageIO
import SwiftData
import UIKit

@MainActor enum PhotoImport {
    static func save(_ data: Data, to location: ScoutLocation, context: ModelContext) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2400,
                ] as CFDictionary), let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.9)
        else { throw CocoaError(.fileReadCorruptFile) }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        var date = Date.distantPast
        if let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = TimeZone(identifier: location.timeZoneIdentifier)
            format.dateFormat = "yyyy:MM:dd HH:mm:ss"
            if let offset = exif?[kCGImagePropertyExifOffsetTimeOriginal] as? String {
                let parts = offset.dropFirst().split(separator: ":")
                if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) {
                    format.timeZone = TimeZone(secondsFromGMT: (offset.hasPrefix("-") ? -1 : 1) * (h * 3600 + m * 60))
                }
            }
            date = format.date(from: text) ?? date
        }
        func coordinate(_ key: CFString, _ reference: CFString, negative: String) -> Double? {
            guard let number = gps?[key] as? Double else { return nil }
            return (gps?[reference] as? String) == negative ? -number : number
        }
        // Retain original tags. Missing EXIF is never replaced by a fabricated capture heading.
        let lat = coordinate(kCGImagePropertyGPSLatitude, kCGImagePropertyGPSLatitudeRef, negative: "S")
        let lon = coordinate(kCGImagePropertyGPSLongitude, kCGImagePropertyGPSLongitudeRef, negative: "W")
        let path = try LocalFiles.write(jpeg, extension: "jpg")
        let media = ScoutMedia(kind: .photo, cleanRelativePath: path, capturedAt: date)
        media.latitude = lat
        media.longitude = lon
        media.heading =
            (gps?[kCGImagePropertyGPSImgDirectionRef] as? String) == "T"
            ? gps?[kCGImagePropertyGPSImgDirection] as? Double : nil
        media.location = location
        if date != .distantPast, let lat, let lon {
            let sun = Astro.sun(date, latitude: lat, longitude: lon)
            media.sunAzimuth = sun.azimuth
            media.sunElevation = sun.elevation
        }
        context.insert(media)
        do { try context.save() } catch {
            context.rollback()
            LocalFiles.remove([path])
            throw error
        }
    }
}
