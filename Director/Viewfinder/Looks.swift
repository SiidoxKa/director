import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

// Creative looks for previewing a grade while framing. Built-in looks are
// simple Core Image recipes; imported .cube LUTs are applied exactly. Looks
// change colour only, never geometry, so framing is unaffected.
enum ViewfinderLook: Equatable, Sendable {
    case natural, warm, cool, tealOrange, bleach, mono, dayForNight
    case lut(name: String)

    static let builtIn: [ViewfinderLook] = [.natural, .warm, .cool, .tealOrange, .bleach, .mono, .dayForNight]

    var id: String {
        switch self {
        case .natural: "natural"
        case .warm: "warm"
        case .cool: "cool"
        case .tealOrange: "teal-orange"
        case .bleach: "bleach"
        case .mono: "mono"
        case .dayForNight: "day-for-night"
        case .lut(let name): "lut:" + name
        }
    }
    init(id: String) {
        if id.hasPrefix("lut:") {
            self = .lut(name: String(id.dropFirst(4)))
        } else {
            self = Self.builtIn.first { $0.id == id } ?? .natural
        }
    }
    var title: String {
        switch self {
        case .natural: String(localized: "Natural")
        case .warm: String(localized: "Warm")
        case .cool: String(localized: "Cool")
        case .tealOrange: String(localized: "Teal & orange")
        case .bleach: String(localized: "Bleach bypass")
        case .mono: String(localized: "Mono")
        case .dayForNight: String(localized: "Day for night")
        case .lut(let name): (name as NSString).deletingPathExtension
        }
    }
}

// Applies a look. A loaded LUT is cached by name so per-frame work is one filter.
final class LookRenderer: @unchecked Sendable {
    private let lock = NSLock()
    private var cachedName: String?
    private var cachedCube: (Int, Data)?

    func apply(_ look: ViewfinderLook, to image: CIImage) -> CIImage {
        switch look {
        case .natural:
            return image
        case .warm:
            return temperature(image, to: 5000).applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.08])
        case .cool:
            return temperature(image, to: 8200).applyingFilter("CIColorControls", parameters: ["inputContrast": 1.04])
        case .tealOrange:
            // Push shadows toward teal and highlights toward orange, then add contrast.
            let split = image.applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputRVector": CIVector(x: 1.08, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 1.0, z: 0.02, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0.06, z: 0.9, w: 0),
                    "inputBiasVector": CIVector(x: -0.02, y: 0.0, z: 0.05, w: 0),
                ])
            return split.applyingFilter("CIColorControls", parameters: ["inputContrast": 1.12, "inputSaturation": 1.12])
        case .bleach:
            return image.applyingFilter(
                "CIColorControls", parameters: ["inputSaturation": 0.45, "inputContrast": 1.28, "inputBrightness": 0.01])
        case .mono:
            return image.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0, "inputContrast": 1.15])
        case .dayForNight:
            return temperature(image, to: 9500)
                .applyingFilter("CIExposureAdjust", parameters: ["inputEV": -1.4])
                .applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.55, "inputContrast": 1.1])
        case .lut(let name):
            guard let (size, data) = cube(named: name) else { return image }
            let filter = CIFilter.colorCubeWithColorSpace()
            filter.cubeDimension = Float(size)
            filter.cubeData = data
            filter.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
            filter.inputImage = image
            return filter.outputImage ?? image
        }
    }

    // Grades a captured photo, applying its EXIF orientation first so pixels are upright.
    func jpeg(_ data: Data, look: ViewfinderLook) -> Data? {
        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CIContext().jpegRepresentation(
            of: apply(look, to: image), colorSpace: space,
            options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.95])
    }

    private func temperature(_ image: CIImage, to kelvin: CGFloat) -> CIImage {
        image.applyingFilter(
            "CITemperatureAndTint",
            parameters: ["inputNeutral": CIVector(x: 6500, y: 0), "inputTargetNeutral": CIVector(x: kelvin, y: 0)])
    }

    private func cube(named name: String) -> (Int, Data)? {
        lock.lock()
        defer { lock.unlock() }
        if cachedName == name { return cachedCube }
        cachedName = name
        cachedCube = (try? LUTLibrary.url(for: name)).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .flatMap { CubeLUT.parse($0) }
        return cachedCube
    }
}

// Parses Adobe/Resolve .cube 3D LUTs into Core Image colour-cube data (RGBA
// float32, red fastest). DOMAIN_MIN/MAX other than 0...1 are rescaled.
enum CubeLUT {
    static func parse(_ text: String) -> (Int, Data)? {
        var size = 0
        var minimum: [Float] = [0, 0, 0]
        var maximum: [Float] = [1, 1, 1]
        var values: [Float] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("TITLE") { continue }
            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.first == "LUT_3D_SIZE", parts.count == 2, let n = Int(parts[1]) {
                size = n
            } else if parts.first == "DOMAIN_MIN", parts.count == 4 {
                minimum = parts.dropFirst().compactMap { Float($0) }
            } else if parts.first == "DOMAIN_MAX", parts.count == 4 {
                maximum = parts.dropFirst().compactMap { Float($0) }
            } else if parts.first == "LUT_1D_SIZE" {
                return nil  // 1D LUTs are not supported for preview
            } else if parts.count == 3, let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]) {
                let rgb = [r, g, b].enumerated().map { i, v in
                    max(0, min(1, (v - minimum[i]) / max(0.0001, maximum[i] - minimum[i])))
                }
                values.append(contentsOf: rgb + [1])
            }
        }
        guard (2...128).contains(size), minimum.count == 3, maximum.count == 3, values.count == size * size * size * 4
        else { return nil }
        return (size, values.withUnsafeBufferPointer { Data(buffer: $0) })
    }
}

// Imported LUT files live in Application Support/LUTs.
enum LUTLibrary {
    static func folder() throws -> URL {
        let url = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("LUTs", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    static func url(for name: String) throws -> URL {
        guard name == URL(fileURLWithPath: name).lastPathComponent, !name.contains("..") else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        return try folder().appendingPathComponent(name)
    }
    static func names() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder().path)) ?? [])
            .filter { $0.lowercased().hasSuffix(".cube") }.sorted()
    }
    // Copies a picked file in after checking it parses as a 3D LUT.
    static func importLUT(from source: URL) throws -> String {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let text = try String(contentsOf: source, encoding: .utf8)
        guard CubeLUT.parse(text) != nil else { throw CocoaError(.fileReadCorruptFile) }
        let name = source.lastPathComponent
        let destination = try url(for: name)
        try? FileManager.default.removeItem(at: destination)
        try Data(text.utf8).write(to: destination, options: .atomic)
        return name
    }
}
