import UniformTypeIdentifiers
import SwiftUI

// Exposure compensation, white balance and an exposure/focus lock, floating
// over the live image so the frame stays visible while adjusting.
struct ImageControlsPanel: View {
    @Binding var controls: ImageControls
    @Binding var importing: Bool
    let isPro: Bool
    let openPro: () -> Void
    let close: () -> Void
    @State private var luts = LUTLibrary.names()
    @State private var importError = false
    private let presets: [(LocalizedStringKey, Double?)] = [
        ("Auto", nil), ("Tungsten", 3200), ("Fluorescent", 4300), ("Daylight", 5600), ("Cloudy", 6500), ("Shade", 7500),
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Image").font(.system(.headline, design: .rounded))
                Spacer()
                Button("Reset") {
                    Haptics.lock()
                    withAnimation(.snappy) { controls = ImageControls() }
                }.font(.subheadline.weight(.semibold)).disabled(controls == ImageControls())
                Button(action: close) {
                    Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 32, height: 32)
                }.accessibilityLabel("Close image controls")
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Look", systemImage: "camera.filters")
                    Spacer()
                    Button {
                        if isPro { importing = true } else { openPro() }
                    } label: {
                        Label("Import LUT", systemImage: isPro ? "square.and.arrow.down" : "lock.fill").font(.caption)
                    }
                }.font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ViewfinderLook.builtIn + luts.map { ViewfinderLook.lut(name: $0) }, id: \.id) { look in
                            chip(look.title, selected: controls.look == look.id) {
                                guard isPro || look == .natural else {
                                    openPro()
                                    return
                                }
                                withAnimation(.smooth) { controls.look = look.id }
                            }
                        }
                    }
                }
                Text("Looks preview a grade and are saved on photos. Clips stay ungraded.").font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Exposure", systemImage: "plusminus.circle")
                    Spacer()
                    Text(verbatim: String(format: "%+.1f EV", controls.exposureBias)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(controls.exposureBias)))
                }.font(.subheadline)
                Slider(
                    value: Binding(get: { Double(controls.exposureBias) }, set: { controls.exposureBias = Float($0) }),
                    in: -2...2, step: 0.1
                ).accessibilityLabel("Exposure compensation")
                    .sensoryFeedback(.selection, trigger: (controls.exposureBias * 2).rounded())
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("White balance", systemImage: "thermometer.sun")
                    Spacer()
                    Text(verbatim: controls.whiteBalance.map { "\(Int($0)) K" } ?? String(localized: "Auto"))
                        .monospacedDigit()
                }.font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                            let selected = controls.whiteBalance == preset.1
                            Button {
                                Haptics.selection()
                                withAnimation(.snappy) { controls.whiteBalance = preset.1 }
                            } label: {
                                Text(preset.0).font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(minHeight: 32)
                                    .background(.white.opacity(selected ? 0.9 : 0.15), in: Capsule())
                                    .foregroundStyle(selected ? Color.black : .white)
                            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                if let kelvin = controls.whiteBalance {
                    Slider(
                        value: Binding(get: { kelvin }, set: { controls.whiteBalance = $0.rounded() }), in: 2500...8000,
                        step: 50
                    ).accessibilityLabel("Colour temperature")
                }
            }
            Toggle(isOn: $controls.locked.animation(.snappy)) {
                Label("Lock exposure and focus", systemImage: controls.locked ? "lock.fill" : "lock.open")
            }.font(.subheadline).sensoryFeedback(.impact(weight: .medium), trigger: controls.locked)
            Text("Tap the image to focus and meter.").font(.caption).foregroundStyle(.white.opacity(0.7))
        }
        .padding(16).frame(maxWidth: 360).cameraPanelSurface()
        .fileImporter(
            isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "cube") ?? .data, .data]
        ) { result in
            guard case .success(let url) = result else { return }
            do {
                let name = try LUTLibrary.importLUT(from: url)
                luts = LUTLibrary.names()
                Haptics.success()
                withAnimation(.smooth) { controls.look = ViewfinderLook.lut(name: name).id }
            } catch {
                Haptics.error()
                importError = true
            }
        }
        .alert("This file is not a 3D .cube LUT.", isPresented: $importError) { Button("OK") {} }
        .tint(Color(hex: 0x7DBDFF))
    }
}

extension ImageControlsPanel {
    fileprivate func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(verbatim: title).font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(minHeight: 32)
                .background(.white.opacity(selected ? 0.9 : 0.15), in: Capsule())
                .foregroundStyle(selected ? Color.black : .white)
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// A focus square that lands where the screen was tapped.
struct FocusRing: View {
    let trigger: Int
    @State private var scale = 1.4
    @State private var opacity = 0.0
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color(hex: 0x7DBDFF), lineWidth: 2)
            .frame(width: 72, height: 72).scaleEffect(scale).opacity(opacity)
            .onAppear { animate() }
            .onChange(of: trigger) { _, _ in animate() }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func animate() {
        scale = 1.4
        opacity = 1
        withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) { scale = 1 }
        withAnimation(.easeOut(duration: 0.4).delay(1.2)) { opacity = 0 }
    }
}
