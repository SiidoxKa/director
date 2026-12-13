import SwiftUI

struct ViewfinderCaptureControls: View {
    let portrait: Bool
    let enabled: Bool
    let busy: Bool
    let savedCount: Int
    let capture: () -> Void
    let openLibrary: () -> Void
    var videoMode = false
    var recordingStart: Date?
    var videoLocked = false
    var toggleVideo: (() -> Void)?
    @Environment(\.directorTheme) private var theme
    var body: some View {
        VStack(spacing: 10) {
            if portrait {
                ZStack {
                    shutter
                    HStack {
                        modeSwitch
                        Spacer()
                        library
                    }
                }.frame(maxWidth: 300)
            } else {
                VStack(spacing: 18) {
                    modeSwitch
                    shutter
                    library
                }
            }
            if savedCount > 0 {
                Text("Frames saved: \(savedCount)").font(.caption2).foregroundStyle(.white)
            }
        }
    }
    @ViewBuilder private var modeSwitch: some View {
        if let toggleVideo {
            Button(action: toggleVideo) {
                Image(systemName: videoLocked ? "lock.fill" : videoMode ? "camera.fill" : "video.fill")
                    .contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44)
            }
            .accessibilityLabel(videoMode ? "Switch to photo" : "Switch to video")
            .accessibilityIdentifier("video-mode").cameraControlSurface().disabled(recordingStart != nil || busy)
        }
    }
    private var shutter: some View {
        Button(action: capture) {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 3).frame(width: 72, height: 72)
                // Photo: white disc. Video: red disc that becomes a stop square while recording.
                RoundedRectangle(cornerRadius: recordingStart != nil ? 6 : 29, style: .continuous)
                    .fill(videoMode ? Color(hex: 0xFF3B30) : .white)
                    .frame(width: recordingStart != nil ? 28 : 58, height: recordingStart != nil ? 28 : 58)
                    .animation(.spring(response: 0.3, dampingFraction: 0.75), value: recordingStart != nil)
                if busy { ProgressView().tint(theme.accent) }
            }.padding(4)
                .overlay(alignment: .bottom) {
                    if let recordingStart {
                        Text(recordingStart, style: .timer).font(.caption.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color(hex: 0xFF3B30), in: Capsule()).foregroundStyle(.white).offset(y: 22)
                    }
                }
        }.buttonStyle(.plain).disabled(!enabled || busy).opacity(enabled ? 1 : 0.45)
            .accessibilityLabel(videoMode ? (recordingStart != nil ? "Stop recording" : "Record clip") : "Capture frame")
            .accessibilityIdentifier("capture")
    }
    private var library: some View {
        Button(action: openLibrary) {
            Image(systemName: "square.stack").frame(width: 48, height: 48)
        }.accessibilityLabel("Saved frames").cameraControlSurface()
    }
}
