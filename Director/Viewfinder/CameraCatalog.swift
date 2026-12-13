import Foundation

struct RecordingMode: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let width: Double
    let height: Double
    let pixelsWide: Int
    let pixelsHigh: Int
}
struct CinemaCamera: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let sensorWidth: Double
    let sensorHeight: Double
    let source: String
    let nominalDimensions: Bool?
    let sourceNote: String
    let modes: [RecordingMode]
}
struct LensSet: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let focalLengths: [Double]
    let isZoom: Bool
    // Manufacturer series carry their brand, published squeeze and source page.
    // Generic sets leave these empty and keep the manual squeeze setting.
    var brand: String? = nil
    var squeeze: Double? = nil
    var source: String? = nil
}
struct CameraCatalog: Codable, Sendable {
    let cameras: [CinemaCamera]
    let lensSets: [LensSet]
    static let result: Result<CameraCatalog, Error> = Result {
        guard let url = Bundle.main.url(forResource: "CinemaCatalog", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let catalog = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard catalog.cameras.count >= 12,
            catalog.cameras.allSatisfy({ camera in
                camera.sensorWidth > 0 && camera.sensorHeight > 0 && !camera.modes.isEmpty
                    && camera.modes.allSatisfy { $0.width > 0 && $0.height > 0 }
            }), !catalog.lensSets.isEmpty,
            catalog.lensSets.allSatisfy({
                !$0.focalLengths.isEmpty && $0.focalLengths.allSatisfy { $0 > 0 } && ($0.squeeze ?? 1) >= 1
            })
        else { throw CocoaError(.fileReadCorruptFile) }
        return catalog
    }
}

enum FramingMath {
    // Rectilinear lens: tan(FOV/2)=sensorDimension/(2*focalLength).
    // Anamorphic squeeze expands the effective horizontal sensor before aspect cropping.
    static func aperture(width: Double, height: Double, squeeze: Double, aspect: Double) -> (Double, Double) {
        let w = max(0.01, width) * max(1, squeeze)
        let h = max(0.01, height)
        let a = max(0.1, aspect)
        return w / h > a ? (h * a, h) : (w, w / a)
    }
    static func fov(sensor: Double, focal: Double) -> Double { Astro.deg(2 * atan(sensor / (2 * max(0.1, focal)))) }
    static func zoom(
        phoneHorizontalFOV: Double, nativeAspect: Double, portrait: Bool, targetWidth: Double, focal: Double,
        aspect: Double
    ) -> Double {
        let x = tan(Astro.rad(phoneHorizontalFOV / 2))
        let y = x / nativeAspect
        let availableX = portrait ? y : x
        let availableY = portrait ? x : y
        return min(availableX, availableY * aspect) / (targetWidth / (2 * max(0.1, focal)))
    }
}

extension FramingMath {
    // Calibration scales the iPhone's half-angle tangent, i.e. its effective
    // field of view, by a measured factor close to 1.
    static func calibrated(_ fov: Double, scale: Double) -> Double {
        Astro.deg(2 * atan(tan(Astro.rad(fov / 2)) * max(0.5, min(1.5, scale))))
    }
    // The angular crop must be applied in tangent space, not by dividing degrees.
    static func achievedFOV(
        phoneHorizontalFOV: Double, nativeAspect: Double, portrait: Bool,
        aspect: Double, zoom: Double
    ) -> Double {
        let x = tan(Astro.rad(phoneHorizontalFOV / 2))
        let y = x / nativeAspect
        let halfWidth = min(portrait ? y : x, (portrait ? x : y) * aspect)
        return Astro.deg(2 * atan(halfWidth / zoom))
    }
    static func bestLensIndex(zooms: [Double], maximums: [Double]) -> Int? {
        guard zooms.count == maximums.count else { return nil }
        let valid = zooms.indices.filter { zooms[$0].isFinite && zooms[$0] > 0 && maximums[$0] >= 1 }
        // Use the longest optical lens that covers the target, minimizing digital crop.
        if let fit = valid.filter({ zooms[$0] >= 1 && zooms[$0] <= maximums[$0] })
            .min(by: { zooms[$0] < zooms[$1] })
        {
            return fit
        }
        // All too wide: the largest requested zoom is the widest physical lens.
        if let wide = valid.filter({ zooms[$0] < 1 }).max(by: { zooms[$0] < zooms[$1] }) { return wide }
        return valid.min { zooms[$0] / maximums[$0] < zooms[$1] / maximums[$1] }
    }
}
