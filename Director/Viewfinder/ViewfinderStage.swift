import AVFoundation
import SwiftUI

struct ViewfinderStage: View {
    let session: AVCaptureSession
    let device: AVCaptureDevice?
    let rotationChanged: (CameraRotation?) -> Void
    var bridge: PreviewBridge?
    var lookFeed: LookFeed?
    var look: ViewfinderLook = .natural
    let nativeAspect: Double
    let aspect: Double
    let setup: CameraSetup
    let ready: Bool
    let roll: Double?
    let heading: Double?
    let pitch: Double?
    @Environment(\.directorTheme) private var theme
    var body: some View {
        GeometryReader { g in
            let layout = FrameGeometry(size: g.size, nativeAspect: nativeAspect, aspect: aspect)
            ZStack {
                Color(hex: 0x081522)
                CameraPreview(session: session, device: device, rotationChanged: rotationChanged, bridge: bridge)
                    .frame(width: layout.preview.width, height: layout.preview.height)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
                if look != .natural, let lookFeed, let bridge {
                    LookPreview(feed: lookFeed, look: look, bridge: bridge)
                        .frame(width: layout.preview.width, height: layout.preview.height)
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                        .transition(.opacity)
                }
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: g.size))
                    p.addRect(layout.frame)
                }.fill(.black.opacity(setup.mask), style: FillStyle(eoFill: true))
                FrameOverlay(
                    thirds: setup.thirds, cross: setup.cross, safe: setup.safe, roll: roll, golden: setup.golden,
                    grid: setup.grid, titleSafe: setup.titleSafe)
                    .frame(width: layout.frame.width, height: layout.frame.height)
                Rectangle().stroke(.white.opacity(0.8), lineWidth: 1)
                    .frame(width: max(1, layout.frame.width - 1), height: max(1, layout.frame.height - 1))
                if !ready {
                    VStack(spacing: 10) {
                        SunHorizon(elevation: 10).frame(width: 64)
                        Text("Ready when you are.").font(.system(.title3, design: .rounded).weight(.semibold))
                        Text("Allow camera access on a physical iPhone to start framing.")
                            .font(.caption).multilineTextAlignment(.center).frame(maxWidth: 250)
                            .fixedSize(horizontal: false, vertical: true)
                    }.foregroundStyle(.white).padding(22)
                        .background(theme.field, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
            }.frame(width: g.size.width, height: g.size.height).clipped()
        }.accessibilityElement(children: .ignore).accessibilityLabel("Live camera frame")
            .accessibilityIdentifier("viewfinder-stage")
    }
}

struct ViewfinderLensLadder: View {
    @Binding var focal: Double
    let lens: LensSet
    let disabled: Bool
    @Environment(\.directorTheme) private var theme
    @Namespace private var highlight
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(lens.focalLengths, id: \.self) { value in
                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { focal = value }
                            Haptics.selection()
                        } label: {
                            VStack(spacing: 3) {
                                Text(verbatim: value.formatted()).font(
                                    .system(.subheadline, design: .rounded).weight(.bold)
                                ).monospacedDigit()
                                Capsule().frame(width: 2, height: focal == value ? 7 : 4)
                            }.frame(minWidth: 44, minHeight: 48)
                                .foregroundStyle(focal == value ? AnyShapeStyle(Color.black) : AnyShapeStyle(.primary))
                                .background {
                                    // One highlight slides between focal lengths.
                                    if focal == value {
                                        Capsule().fill(.white).matchedGeometryEffect(id: "focal", in: highlight)
                                    }
                                }
                        }.buttonStyle(.plain).id(value).accessibilityLabel("\(Int(value)) mm")
                            .accessibilityAddTraits(focal == value ? .isSelected : [])
                            .accessibilityIdentifier("focal-\(Int(value))").disabled(disabled)
                    }
                }.padding(4)
            }.onChange(of: focal) { _, value in withAnimation { proxy.scrollTo(value, anchor: .center) } }
                .onAppear { proxy.scrollTo(focal, anchor: .center) }
        }.cameraControlSurface().frame(height: 56)
    }
}
