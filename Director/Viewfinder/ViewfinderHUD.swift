import SwiftUI

struct ViewfinderHUD: View {
    let cameraName: String
    let modeName: String
    let recordingArea: String
    let aspect: Double
    let focal: Double
    let horizontalAngle: Double
    let verticalAngle: Double
    let nominal: Bool
    let warning: String?
    let heading: Double?
    let pitch: Double?
    let portrait: Bool
    let openOptions: () -> Void
    let openHelp: () -> Void
    let hideControls: () -> Void
    let openSettings: (() -> Void)?
    let selectModule: ((DirectorTab) -> Void)?
    let goHome: (() -> Void)?
    var openControls: (() -> Void)? = nil
    var controlsActive = false
    var openKits: (() -> Void)? = nil
    @Environment(\.directorTheme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                if let goHome {
                    Button(action: goHome) {
                        Image(systemName: "house").frame(width: 44, height: 44)
                    }.accessibilityLabel("Home").accessibilityIdentifier("tool-home").cameraControlSurface()
                } else if let selectModule {
                    Menu {
                        Button {
                            selectModule(.sun)
                        } label: {
                            Label("Sun & Moon", systemImage: "sun.max")
                        }
                        Button {
                            selectModule(.scout)
                        } label: {
                            Label("Scout", systemImage: "mappin.and.ellipse")
                        }
                    } label: {
                        Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                    }.accessibilityLabel("Tools").accessibilityIdentifier("camera-modules").cameraControlSurface()
                }
                if !portrait { cameraButton }
                Spacer(minLength: 0)
                Button(action: hideControls) {
                    Image(systemName: "eye.slash").frame(width: 44, height: 44)
                }.accessibilityLabel("Hide controls").accessibilityIdentifier("hide-camera-controls")
                    .cameraControlSurface()
                if let openKits {
                    Button(action: openKits) {
                        Image(systemName: "square.stack.3d.up").frame(width: 44, height: 44)
                    }.accessibilityLabel("Camera kits").accessibilityIdentifier("camera-kits").cameraControlSurface()
                }
                if let openControls {
                    Button(action: openControls) {
                        Image(systemName: controlsActive ? "camera.aperture" : "slider.vertical.3")
                            .symbolEffect(.bounce, value: controlsActive).frame(width: 44, height: 44)
                    }.accessibilityLabel("Image controls").accessibilityIdentifier("image-controls")
                        .cameraControlSurface()
                }
                Button(action: openHelp) {
                    Image(systemName: "info.circle").frame(width: 44, height: 44)
                }.accessibilityLabel("Framing accuracy").cameraControlSurface()
                if let openSettings {
                    Button(action: openSettings) {
                        Image(systemName: "gearshape").frame(width: 44, height: 44)
                    }.accessibilityLabel("Settings").accessibilityIdentifier("settings").cameraControlSurface()
                }
            }
            if portrait { cameraButton.frame(maxWidth: .infinity) }
            if let warning {
                Text(LocalizedStringKey(warning)).font(.caption).multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .cameraPanelSurface()
                    .frame(maxWidth: 580)
            }
            Spacer()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Focal length on your camera").font(.caption2)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(verbatim: focal.formatted()).font(.system(size: 40, weight: .semibold, design: .rounded))
                            .contentTransition(.numericText(value: focal)).animation(.snappy, value: focal)
                            .monospacedDigit()
                            .accessibilityIdentifier("selected-focal")
                        Text(verbatim: "mm").font(.caption)
                        Text(verbatim: String(format: "· %.2f:1", aspect)).font(.caption).monospacedDigit()
                    }
                    Text(verbatim: String(format: "H %.1f°  V %.1f°", horizontalAngle, verticalAngle))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary).accessibilityIdentifier(
                            "target-fov")
                    if let heading {
                        HStack(spacing: 12) {
                            Text("Heading \(Int(heading))°")
                            if let pitch { Text("Tilt \(Int(pitch))°") }
                        }.font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                    }
                    if nominal { Text("Nominal sensor area").font(.caption2) }
                }.padding(14).cameraPanelSurface()
                Spacer()
            }.allowsHitTesting(false)
            Color.clear.frame(height: portrait ? 170 : 66)
        }.padding(.horizontal, 12).padding(.vertical, 10).buttonStyle(.plain)
    }

    private var cameraButton: some View {
        Button(action: openOptions) {
            HStack(spacing: 10) {
                Image(systemName: "camera.aperture").font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: cameraName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    // One line that shrinks on small landscape screens (iPhone Duo outer display).
                    Text(verbatim: modeName + " · " + recordingArea)
                        .font(.caption2).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Image(systemName: "slider.horizontal.3")
            }.padding(.horizontal, 16).frame(minHeight: 54).contentShape(Capsule())
        }.accessibilityLabel("Camera and recording format").accessibilityValue(
            cameraName + " · " + modeName + " · " + recordingArea
        )
        .accessibilityIdentifier("camera-setup").cameraControlSurface()
    }
}

// Floating camera chrome: white marks on glass, like the icon's slate on its sky.
// Liquid Glass on iOS 26+, a dark system material on iOS 18.
private struct CameraControlSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            // Glass is not hit-testable: without contentShape only the label's glyphs respond.
            content.foregroundStyle(.white).contentShape(Capsule()).glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content.foregroundStyle(.white).contentShape(Capsule()).background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
        }
    }
}
private struct CameraPanelSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if #available(iOS 26, *) {
            content.foregroundStyle(.white).glassEffect(.regular, in: shape)
        } else {
            content.foregroundStyle(.white).background(.ultraThinMaterial, in: shape)
                .environment(\.colorScheme, .dark)
        }
    }
}
extension View {
    func cameraControlSurface() -> some View { modifier(CameraControlSurface()) }
    func cameraPanelSurface() -> some View { modifier(CameraPanelSurface()) }
}
