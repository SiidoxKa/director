import Foundation
import ImageIO
import UIKit

enum LocalFiles {
    static func root() throws -> URL {
        let url = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("Media", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    static func url(_ path: String) throws -> URL {
        guard path == URL(fileURLWithPath: path).lastPathComponent, !path.contains("..") else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        return try root().appendingPathComponent(path)
    }
    static func write(_ data: Data, extension ext: String) throws -> String {
        let name = UUID().uuidString + "." + ext
        try data.write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return name
    }
    static func image(_ path: String?) -> UIImage? {
        guard let path, let url = try? url(path) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
    static func thumbnail(_ path: String?, maxDimension: Int = 400) -> UIImage? {
        guard let path, let url = try? url(path), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxDimension,
                ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
    static func remove(_ paths: [String]) {
        for path in paths { if let url = try? url(path) { try? FileManager.default.removeItem(at: url) } }
    }
}
