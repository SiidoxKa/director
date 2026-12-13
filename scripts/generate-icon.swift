import Foundation
import ImageIO

// Copies a 1024 × 1024 opaque PNG into the app icon set without altering the artwork.
// Usage: swift scripts/generate-icon.swift /path/to/AppIcon-1024.png
let root = URL(fileURLWithPath: CommandLine.arguments[0])
    .deletingLastPathComponent().deletingLastPathComponent()
guard CommandLine.arguments.count > 1 else {
    fatalError("Usage: swift scripts/generate-icon.swift /path/to/AppIcon-1024.png")
}
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = root.appendingPathComponent(
    "Director/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
    let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
    properties[kCGImagePropertyPixelWidth] as? Int == 1024,
    properties[kCGImagePropertyPixelHeight] as? Int == 1024,
    properties[kCGImagePropertyHasAlpha] as? Bool != true
else {
    fatalError("The production icon must be an opaque 1024 × 1024 image")
}
try Data(contentsOf: source).write(to: destination, options: .atomic)
print("Installed the owner's original 1024 × 1024 icon without altering its artwork")
