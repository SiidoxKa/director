import SwiftUI

struct CameraSetup: Equatable {
    var cameraID = "sony-fx3", modeIndex = 0, lensID = "spherical-primes", focal = 35.0, squeeze = 1.0,
        aspectID = "16:9"
    var customWidth = 36.0, customHeight = 24.0, customAspect = 2.0
    var thirds = true, cross = true, safe = false, level = true, mask = 0.85
    var golden = false, grid = false, titleSafe = false
    // Focal reducer (speed booster) factor: 0.71× turns a 50 mm into a 35.5 mm angle.
    var reducer = 1.0
    // The focal length that actually forms the image after a reducer.
    var effectiveFocal: Double { focal * reducer }
    var aspect: Double {
        ["1.33": 1.33, "1.66": 1.66, "16:9": 16.0 / 9, "1.85": 1.85, "2.0": 2, "2.39": 2.39, "9:16": 9.0 / 16][aspectID]
            ?? customAspect
    }
    func camera(_ c: CameraCatalog) -> CinemaCamera? { c.cameras.first { $0.id == cameraID } }
    func mode(_ c: CameraCatalog) -> RecordingMode? {
        guard let camera = camera(c) else { return nil }
        return camera.modes[max(0, min(modeIndex, camera.modes.count - 1))]
    }
    func aperture(_ c: CameraCatalog) -> (Double, Double) {
        let m = mode(c)
        return FramingMath.aperture(
            width: m?.width ?? customWidth, height: m?.height ?? customHeight, squeeze: squeeze, aspect: aspect)
    }
}

struct CameraOptions: View {
    @State private var showPaywall = false
    @Binding var setup: CameraSetup
    var defaultsOnly = false
    let catalog: CameraCatalog
    let openPro: () -> Void
    @EnvironmentObject private var entitlement: EntitlementManager
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Camera body") {
                    ForEach(catalog.cameras) { camera in
                        Button {
                            if FeatureAccess.allowsCamera(camera.id, isPro: entitlement.isPro) {
                                setup.cameraID = camera.id
                                setup.modeIndex = 0
                            } else {
                                showPaywall = true
                            }
                        } label: {
                            HStack {
                                Text(verbatim: camera.name)
                                Spacer()
                                Image(
                                    systemName: !FeatureAccess.allowsCamera(camera.id, isPro: entitlement.isPro)
                                        ? "lock" : setup.cameraID == camera.id ? "checkmark" : "")
                            }
                        }
                    }
                    Button("Custom camera") {
                        if entitlement.isPro { setup.cameraID = "custom" } else { showPaywall = true }
                    }
                    if setup.cameraID == "custom" {
                        number("Sensor width (mm)", value: $setup.customWidth, range: 1...100)
                        number("Sensor height (mm)", value: $setup.customHeight, range: 1...100)
                    } else if let camera = setup.camera(catalog) {
                        if !defaultsOnly {
                            Picker("Recording mode", selection: $setup.modeIndex) {
                                ForEach(Array(camera.modes.enumerated()), id: \.offset) { i, m in
                                    Text(verbatim: "\(m.id) · \(m.width.formatted()) × \(m.height.formatted()) mm").tag(
                                        i)
                                }
                            }
                        }
                        Link("Manufacturer source", destination: URL(string: camera.source)!)
                        Text(LocalizedStringKey(camera.sourceNote)).font(.footnote)
                    }
                }.directorRows()
                if !defaultsOnly {
                    Section("Lens") {
                        ForEach(catalog.lensSets.filter { $0.brand == nil }) { lensRow($0) }
                        Picker(
                            "Focal reducer",
                            selection: Binding(
                                get: { setup.reducer },
                                set: { if entitlement.isPro { setup.reducer = $0 } else { showPaywall = true } })
                        ) {
                            Text("None").tag(1.0)
                            Text(verbatim: "0.71×").tag(0.71)
                            Text(verbatim: "0.64×").tag(0.64)
                        }
                        Picker(
                            "Anamorphic squeeze",
                            selection: Binding(
                                get: { setup.squeeze },
                                set: { if entitlement.isPro { setup.squeeze = $0 } else { showPaywall = true } })
                        ) {
                            ForEach([1.0, 1.3, 1.5, 1.8, 2.0], id: \.self) {
                                Text(verbatim: "\($0.formatted())×").tag($0)
                            }
                        }
                    }.directorRows()
                }
                if !defaultsOnly {
                    LensSeriesSection(catalog: catalog, selectedID: setup.lensID) { lensRow($0) }
                }
                Section("Frame lines") {
                    ForEach(["1.33", "1.66", "16:9", "1.85", "2.0", "2.39", "9:16", "custom"], id: \.self) { aspect in
                        Button {
                            if FeatureAccess.allowsAspect(aspect, isPro: entitlement.isPro) {
                                setup.aspectID = aspect
                            } else {
                                showPaywall = true
                            }
                        } label: {
                            HStack {
                                if aspect == "custom" { Text("Custom ratio") } else { Text(verbatim: aspect) }
                                Spacer()
                                Image(
                                    systemName: !FeatureAccess.allowsAspect(aspect, isPro: entitlement.isPro)
                                        ? "lock" : setup.aspectID == aspect ? "checkmark" : "")
                            }
                        }
                    }
                    if setup.aspectID == "custom" { number("Aspect ratio", value: $setup.customAspect, range: 0.2...5) }
                    if !defaultsOnly { Slider(value: $setup.mask, in: 0...1) { Text("Mask opacity") } }
                }.directorRows()
                if !defaultsOnly {
                    Section("Overlays") {
                        Toggle("Rule of thirds", isOn: $setup.thirds)
                        Toggle("Golden ratio", isOn: $setup.golden)
                        Toggle("Grid", isOn: $setup.grid)
                        Toggle("Center cross", isOn: $setup.cross)
                        Toggle("Action safe (90%)", isOn: $setup.safe)
                        Toggle("Title safe (80%)", isOn: $setup.titleSafe)
                        Toggle("Horizon level", isOn: $setup.level)
                    }.directorRows()
                }
            }.directorList().sensoryFeedback(.selection, trigger: setup).navigationTitle("Camera setup").toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }.sheet(isPresented: $showPaywall) { PaywallView().directorAppearance() }
    }
    private func lensRow(_ lens: LensSet) -> some View {
        Button {
            if FeatureAccess.allowsLensSet(lens.id, isPro: entitlement.isPro) {
                setup.lensID = lens.id
                if let closest = lens.focalLengths.min(by: { abs($0 - setup.focal) < abs($1 - setup.focal) }) {
                    setup.focal = closest
                }
                // A manufacturer anamorphic series has a fixed, published squeeze.
                if let squeeze = lens.squeeze { setup.squeeze = squeeze }
            } else {
                showPaywall = true
            }
        } label: {
            HStack {
                if lens.brand == nil { Text(LocalizedStringKey(lens.name)) } else { Text(verbatim: lens.name) }
                Spacer()
                Image(
                    systemName: !FeatureAccess.allowsLensSet(lens.id, isPro: entitlement.isPro)
                        ? "lock" : setup.lensID == lens.id ? "checkmark" : "")
            }
        }
    }
    private func number(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(
                title,
                value: Binding(
                    get: { value.wrappedValue },
                    set: { value.wrappedValue = min(range.upperBound, max(range.lowerBound, $0)) }), format: .number
            ).keyboardType(.decimalPad).multilineTextAlignment(.trailing).monospacedDigit().frame(maxWidth: 120)
        }
    }
}
