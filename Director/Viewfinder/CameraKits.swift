import CoreImage.CIFilterBuiltins
import Foundation
import SwiftUI

// A saved camera package: body, recording mode, lens series, focal length,
// squeeze, reducer and frame line. Overlays and mask stay as the user set them.
// Kits are preferences, stored as JSON in UserDefaults, so the SwiftData
// customer store and its schema are untouched.
struct CameraKit: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var cameraID: String
    var modeIndex: Int
    var lensID: String
    var focal: Double
    var squeeze: Double
    var reducer: Double
    var aspectID: String
    var customWidth: Double
    var customHeight: Double
    var customAspect: Double

    init(name: String, setup: CameraSetup) {
        self.name = name
        cameraID = setup.cameraID
        modeIndex = setup.modeIndex
        lensID = setup.lensID
        focal = setup.focal
        squeeze = setup.squeeze
        reducer = setup.reducer
        aspectID = setup.aspectID
        customWidth = setup.customWidth
        customHeight = setup.customHeight
        customAspect = setup.customAspect
    }

    // Missing keys fall back to defaults so kits saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = CameraSetup()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        cameraID = try c.decodeIfPresent(String.self, forKey: .cameraID) ?? base.cameraID
        modeIndex = try c.decodeIfPresent(Int.self, forKey: .modeIndex) ?? 0
        lensID = try c.decodeIfPresent(String.self, forKey: .lensID) ?? base.lensID
        focal = try c.decodeIfPresent(Double.self, forKey: .focal) ?? base.focal
        squeeze = try c.decodeIfPresent(Double.self, forKey: .squeeze) ?? 1
        reducer = try c.decodeIfPresent(Double.self, forKey: .reducer) ?? 1
        aspectID = try c.decodeIfPresent(String.self, forKey: .aspectID) ?? base.aspectID
        customWidth = try c.decodeIfPresent(Double.self, forKey: .customWidth) ?? base.customWidth
        customHeight = try c.decodeIfPresent(Double.self, forKey: .customHeight) ?? base.customHeight
        customAspect = try c.decodeIfPresent(Double.self, forKey: .customAspect) ?? base.customAspect
    }

    // Applies the optics while keeping the user's overlays, mask and level.
    func applied(to setup: CameraSetup) -> CameraSetup {
        var s = setup
        s.cameraID = cameraID
        s.modeIndex = modeIndex
        s.lensID = lensID
        s.focal = focal
        s.squeeze = squeeze
        s.reducer = reducer
        s.aspectID = aspectID
        s.customWidth = customWidth
        s.customHeight = customHeight
        s.customAspect = customAspect
        return s
    }

    func matches(_ setup: CameraSetup) -> Bool {
        CameraKit(name: name, setup: setup).optics == optics
    }

    private var optics: [String] {
        [cameraID, "\(modeIndex)", lensID, "\(squeeze)", "\(reducer)", aspectID, "\(customWidth)", "\(customHeight)",
            "\(customAspect)"]
    }

    // Free users can apply only kits made of free choices; Pro unlocks the rest.
    func isAllowed(isPro: Bool) -> Bool {
        if isPro { return true }
        return cameraID != "custom" && FeatureAccess.allowsCamera(cameraID, isPro: false)
            && FeatureAccess.allowsLensSet(lensID, isPro: false) && FeatureAccess.allowsAspect(aspectID, isPro: false)
            && squeeze == 1 && reducer == 1
    }
}

@MainActor
final class CameraKitStore: ObservableObject {
    static let key = "director.cameraKits"
    static let shared = CameraKitStore()
    @Published private(set) var kits: [CameraKit] = []
    private let defaults: UserDefaults

    init(defaults: UserDefaults? = nil) {
        let resolved = defaults ?? Self.launchDefaults()
        self.defaults = resolved
        let defaults = resolved
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode([CameraKit].self, from: data)
        {
            kits = saved
        }
    }
    func add(name: String, setup: CameraSetup) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        kits.insert(CameraKit(name: trimmed.isEmpty ? String(localized: "Camera kit") : trimmed, setup: setup), at: 0)
        persist()
    }
    // Adds a kit received from another phone as a new entry, never replacing one.
    func importKit(_ kit: CameraKit) {
        var copy = kit
        copy.id = UUID()
        kits.insert(copy, at: 0)
        persist()
    }
    func rename(_ kit: CameraKit, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = kits.firstIndex(where: { $0.id == kit.id }) else { return }
        kits[i].name = trimmed
        persist()
    }
    func remove(_ kit: CameraKit) {
        kits.removeAll { $0.id == kit.id }
        persist()
    }
    // UI tests run with an isolated store, matching the in-memory SwiftData store.
    private static func launchDefaults() -> UserDefaults {
        #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-director-ui-testing"),
                let suite = UserDefaults(suiteName: "director-ui-testing")
            {
                suite.removePersistentDomain(forName: "director-ui-testing")
                return suite
            }
        #endif
        return .standard
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(kits) { defaults.set(data, forKey: Self.key) }
    }
}

// Floating list of saved kits over the live image. Tapping a kit switches the
// whole camera package at once; long-press to rename or delete.
struct CameraKitsPanel: View {
    @ObservedObject var store: CameraKitStore
    @Binding var setup: CameraSetup
    let catalog: CameraCatalog
    let isPro: Bool
    let openPro: () -> Void
    let close: () -> Void
    @State private var naming = false
    @State private var sharing: CameraKit?
    @State private var copied = false
    @State private var renaming: CameraKit?
    @State private var name = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Camera kits").font(.system(.headline, design: .rounded))
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 32, height: 32)
                }.accessibilityLabel("Close camera kits")
            }
            if let sharing {
                shareView(sharing)
            } else if store.kits.isEmpty {
                Text("Save your camera, lens and frame line to switch setups in one tap.")
                    .font(.caption).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(store.kits) { kit in row(kit) }
                    }
                }.frame(maxHeight: 210)
            }
            if sharing == nil {
            Button {
                name = suggestedName
                naming = true
            } label: {
                Label("Save current setup", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40).background(.white.opacity(0.18), in: Capsule())
            }.pressable().accessibilityIdentifier("save-camera-kit")
            }
        }
        .padding(16).frame(maxWidth: 360).cameraPanelSurface()
        .alert("Save camera kit", isPresented: $naming) {
            TextField("Kit name", text: $name).accessibilityIdentifier("camera-kit-name")
            Button("Save") {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { store.add(name: name, setup: setup) }
                Haptics.success()
            }.accessibilityIdentifier("confirm-camera-kit")
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Rename kit", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
        ) {
            TextField("Kit name", text: $name)
            Button("Save") {
                if let renaming { store.rename(renaming, to: name) }
                Haptics.success()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func row(_ kit: CameraKit) -> some View {
        let active = kit.matches(setup)
        let allowed = kit.isAllowed(isPro: isPro)
        return Button {
            guard allowed else {
                Haptics.warning()
                openPro()
                return
            }
            Haptics.lock()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { setup = kit.applied(to: setup) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: active ? "checkmark.circle.fill" : allowed ? "camera.aperture" : "lock.fill")
                    .foregroundStyle(active ? Color(hex: 0x7DBDFF) : .white.opacity(0.8))
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: kit.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(verbatim: summary(kit)).font(.caption2).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(minHeight: 48)
            .background(.white.opacity(active ? 0.22 : 0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .pressable(0.98)
        .contextMenu {
            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { sharing = kit }
            } label: {
                Label("Share as QR code", systemImage: "qrcode")
            }
            Button {
                name = kit.name
                renaming = kit
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Button(role: .destructive) {
                Haptics.warning()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { store.remove(kit) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(allowed ? "Applies this camera kit" : "Requires Director Pro")
    }

    private func shareView(_ kit: CameraKit) -> some View {
        VStack(spacing: 10) {
            if let image = CameraKitLink.qrImage(for: kit) {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(width: 150, height: 150)
                    .padding(8).background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("QR code for \(kit.name)")
            }
            Text(verbatim: kit.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text("Scan with the iPhone Camera to add this kit in Director.").font(.caption)
                .foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button {
                    if let url = CameraKitLink.url(for: kit) { UIPasteboard.general.url = url }
                    Haptics.success()
                    copied = true
                } label: {
                    Label(copied ? "Copied" : "Copy link", systemImage: copied ? "checkmark" : "link")
                        .font(.caption.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 36)
                        .background(.white.opacity(0.18), in: Capsule())
                }.pressable()
                Button {
                    copied = false
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { sharing = nil }
                } label: {
                    Text("Back").font(.caption.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 36)
                        .background(.white.opacity(0.18), in: Capsule())
                }.pressable()
            }
        }.frame(maxWidth: .infinity)
    }

    private func summary(_ kit: CameraKit) -> String {
        let camera = catalog.cameras.first { $0.id == kit.cameraID }?.name ?? String(localized: "Custom camera")
        let lens = catalog.lensSets.first { $0.id == kit.lensID }?.name ?? ""
        var parts = [camera, lens, "\(kit.focal.formatted()) mm", aspectLabel(kit.aspectID, custom: kit.customAspect)]
        if kit.squeeze > 1 { parts.append("\(kit.squeeze.formatted())×") }
        if kit.reducer != 1 { parts.append(String(format: "%.2f×", kit.reducer)) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
    private var suggestedName: String {
        let camera = setup.camera(catalog)?.name ?? String(localized: "Custom camera")
        let lens = catalog.lensSets.first { $0.id == setup.lensID }?.name ?? ""
        return [camera, lens, aspectLabel(setup.aspectID, custom: setup.customAspect)].filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
    private func aspectLabel(_ id: String, custom: Double) -> String {
        id == "custom" ? String(format: "%.2f:1", custom) : id
    }
}

// A kit travels as a director://kit link carrying compact JSON, shown as a QR
// code. Scanning it with the iPhone Camera opens Director, which asks before adding.
enum CameraKitLink {
    static func url(for kit: CameraKit) -> URL? {
        guard let data = try? JSONEncoder().encode(kit) else { return nil }
        let encoded = data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        var components = URLComponents()
        components.scheme = "director"
        components.host = "kit"
        components.queryItems = [URLQueryItem(name: "d", value: encoded)]
        return components.url
    }
    static func kit(from url: URL) -> CameraKit? {
        guard url.scheme == "director", url.host == "kit",
            let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?
                .value, value.count < 4000
        else { return nil }
        var base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64), var kit = try? JSONDecoder().decode(CameraKit.self, from: data) else {
            return nil
        }
        // Treat incoming text as data: bound the name and fall back to defaults.
        kit.name = String(kit.name.prefix(80))
        if kit.name.isEmpty { kit.name = String(localized: "Camera kit") }
        return kit
    }
    @MainActor static func qrImage(for kit: CameraKit) -> UIImage? {
        guard let url = url(for: kit) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
            let image = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
