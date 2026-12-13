import AVFoundation
import Combine
import SwiftUI

@MainActor final class AudioField: ObservableObject {
    @Published var recording = false
    @Published var level: Float = -160
    @Published var elapsed = 0.0
    @Published var error: String?
    @Published var finished: String?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var noiseOnly = false
    private var request = UUID()
    private var playRequest = UUID()
    private var starting = false
    // Session activation can block on audio hardware; serialize it off the UI thread.
    nonisolated private static let sessionQueue = DispatchQueue(label: "director.audio-session")
    private func activate(recording: Bool) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Self.sessionQueue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    if recording {
                        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                    } else {
                        try session.setCategory(.playback)
                    }
                    try session.setActive(true)
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
    private func deactivate() {
        Self.sessionQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    func start(noiseOnly: Bool = false) async {
        guard !starting && !recording else { return }
        stopPlayback()
        starting = true
        let token = UUID()
        request = token
        defer { starting = false }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = String(localized: "Microphone access is off in iPhone Settings.")
            return
        }
        do {
            self.noiseOnly = noiseOnly
            finished = nil
            elapsed = 0
            guard request == token else { return }
            try await activate(recording: true)
            guard request == token else {
                deactivate()
                return
            }
            let name = UUID().uuidString + ".m4a"
            let url = try LocalFiles.url(name)
            let rec = try AVAudioRecorder(
                url: url,
                settings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
                ])
            rec.isMeteringEnabled = true
            guard rec.record() else { throw CocoaError(.fileWriteUnknown) }
            recorder = rec
            recording = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let rec = self.recorder else { return }
                    rec.updateMeters()
                    self.level = rec.averagePower(forChannel: 0)
                    self.elapsed = rec.currentTime
                    if self.elapsed >= 120 { self.stop() }
                }
            }
        } catch {
            self.error = error.localizedDescription
            recording = false
            deactivate()
        }
    }
    func stop(discard: Bool = false) {
        request = UUID()
        timer?.invalidate()
        timer = nil
        if let recorder {
            let name = recorder.url.lastPathComponent
            elapsed = recorder.currentTime
            recorder.stop()
            deactivate()
            if discard || noiseOnly { LocalFiles.remove([name]) } else { finished = name }
        }
        recorder = nil
        recording = false
    }
    func play(_ path: String) {
        guard !recording && !starting else { return }
        stopPlayback()
        let token = UUID()
        playRequest = token
        Task {
            do {
                try await activate(recording: false)
                guard playRequest == token else {
                    deactivate()
                    return
                }
                player = try AVAudioPlayer(contentsOf: LocalFiles.url(path))
                guard player?.play() == true else { throw CocoaError(.fileReadUnknown) }
            } catch {
                self.error = error.localizedDescription
                deactivate()
            }
        }
    }
    func stopPlayback() {
        playRequest = UUID()
        guard let player else { return }
        player.stop()
        self.player = nil
        deactivate()
    }
}

struct NoiseMeter: View {
    let save: (Double) -> Void
    @StateObject private var audio = AudioField()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Relative noise meter").font(.title)
                Text(verbatim: "\(Int(audio.level)) dBFS").font(.system(.largeTitle, design: .monospaced))
                ProgressView(value: Double(max(-80, audio.level) + 80), total: 80).padding()
                Text("Relative microphone level, not calibrated dB SPL. Device gain and distance affect this reading.")
                    .multilineTextAlignment(.center)
                Button("Save reading") {
                    save(Double(audio.level))
                    audio.stop(discard: true)
                    dismiss()
                }.primaryAction().disabled(!audio.recording)
                if let error = audio.error { Text(error) }
            }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).directorScreenBackground()
                .navigationTitle("Noise level").toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
        }
        .task { await audio.start(noiseOnly: true) }.onDisappear { audio.stop(discard: true) }
    }
}
