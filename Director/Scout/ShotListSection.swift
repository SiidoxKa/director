import SwiftUI

// The location's shot list: numbered, reorderable, ticked off on the day, each
// optionally linked to a Viewfinder frame from this location.
struct ShotListSection: View {
    let location: ScoutLocation
    @ObservedObject var store: ShotStore
    @State private var title = ""
    @State private var editing: Shot?
    @Environment(\.directorTheme) private var theme
    var body: some View {
        let shots = store.list(for: location.id)
        Section {
            ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                row(index: index, shot: shot)
            }
            .onMove { store.move(in: location.id, from: $0, to: $1) }
            .onDelete { offsets in
                Haptics.warning()
                withAnimation { store.remove(at: offsets, in: location.id) }
            }
            HStack {
                TextField("Add a shot", text: $title).submitLabel(.done).onSubmit(add)
                    .accessibilityIdentifier("new-shot")
                Button(action: add) {
                    Image(systemName: "plus.circle").font(.title3)
                }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityLabel("Add shot")
            }
        } header: {
            HStack {
                Text("Shot list")
                Spacer()
                if !shots.isEmpty {
                    Text(verbatim: "\(shots.filter(\.done).count)/\(shots.count)").monospacedDigit()
                }
            }
        }.directorRows()
            .sheet(item: $editing) { shot in
                ShotEditor(shot: shot, frames: frames) { store.update($0, in: location.id) }.directorAppearance()
            }
    }
    private var frames: [ScoutMedia] { location.media.sorted { $0.capturedAt < $1.capturedAt } }
    private func add() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Haptics.selection()
        withAnimation(.snappy) { store.add(trimmed, to: location.id) }
        title = ""
    }
    private func row(index: Int, shot: Shot) -> some View {
        HStack(spacing: 12) {
            Button {
                var updated = shot
                updated.done.toggle()
                if updated.done { Haptics.success() } else { Haptics.selection() }
                withAnimation(.snappy) { store.update(updated, in: location.id) }
            } label: {
                // A round badge like the rest of the app; filled with the accent once done.
                Text(verbatim: "\(index + 1)").font(.footnote.weight(.bold)).monospacedDigit()
                    .frame(width: 32, height: 32)
                    .foregroundStyle(shot.done ? theme.accentInk : theme.text)
                    .background(shot.done ? theme.accent : Color.primary.opacity(0.10), in: Circle())
                    .overlay(Circle().strokeBorder(shot.done ? .clear : theme.glassBorder, lineWidth: 1))
                    .overlay {
                        if shot.done {
                            Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(theme.accentInk)
                        }
                    }
            }.buttonStyle(.plain).accessibilityLabel(
                shot.done ? "Mark shot \(index + 1) not done" : "Mark shot \(index + 1) done")
            Button {
                editing = shot
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: shot.title).strikethrough(shot.done).foregroundStyle(theme.text)
                        let detail = [shot.framing, shot.notes].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !detail.isEmpty {
                            Text(verbatim: detail).font(.caption).foregroundStyle(theme.secondary).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    if let id = shot.frameID, let frame = frames.first(where: { $0.id == id }),
                        let image = LocalFiles.thumbnail(frame.cleanRelativePath, maxDimension: 160)
                    {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 56, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}

private struct ShotEditor: View {
    @State var shot: Shot
    let frames: [ScoutMedia]
    let save: (Shot) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Shot", text: $shot.title)
                    TextField("Framing (for example WS · 35 mm · dolly in)", text: $shot.framing)
                    TextField("Notes", text: $shot.notes, axis: .vertical).lineLimit(3...8)
                    Toggle("Done", isOn: $shot.done)
                }.directorRows()
                if !frames.isEmpty {
                    Section("Reference frame") {
                        Picker("Frame", selection: $shot.frameID) {
                            Text("None").tag(UUID?.none)
                            ForEach(frames) { frame in
                                Text(verbatim: "\(frame.captureTimeLabel) · \(frame.cameraName ?? "")").tag(
                                    UUID?.some(frame.id))
                            }
                        }
                    }.directorRows()
                }
            }
            .directorList().navigationTitle("Shot").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Haptics.success()
                        save(shot)
                        dismiss()
                    }.disabled(shot.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
