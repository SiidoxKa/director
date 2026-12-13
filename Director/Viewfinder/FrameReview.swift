import CoreLocation
import Photos
import SwiftData
import SwiftUI

struct FrameLibrary: View {
    let openPro: () -> Void
    @Query(sort: \ScoutMedia.capturedAt, order: .reverse) private var frames: [ScoutMedia]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            ForEach(frames) { frame in
                NavigationLink {
                    FrameReview(media: frame, openPro: openPro)
                } label: {
                    HStack {
                        if let image = LocalFiles.thumbnail(frame.cleanRelativePath) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 90, height: 60).clipped()
                        }
                        VStack(alignment: .leading) {
                            Text(verbatim: frame.cameraName ?? "")
                            Text(frame.captureTimeLabel)
                            Text(frame.location?.name ?? String(localized: "Unassigned frame")).font(.caption)
                        }
                    }
                }
            }.directorRows()
        }.directorList().navigationTitle("Saved frames").overlay {
            if frames.isEmpty { ContentUnavailableView("No saved frames", systemImage: "photo") }
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
    }
}
struct FrameReview: View {
    @State private var showPaywall = false
    @Bindable var media: ScoutMedia
    let openPro: () -> Void
    @Query private var locations: [ScoutLocation]
    @EnvironmentObject private var entitlement: EntitlementManager
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var name = ""
    @State private var error: String?
    @State private var annotated = true
    @State private var photoSaved = false
    var body: some View {
        NavigationStack {
            Form {
                if let image = LocalFiles.image(annotated ? media.annotatedRelativePath : media.cleanRelativePath) {
                    Image(uiImage: image).resizable().scaledToFit().listRowInsets(EdgeInsets()).directorRows()
                }
                Toggle("Show metadata bar", isOn: $annotated).directorRows()
                if !nearbyLocations.isEmpty {
                    Section("Nearby locations") {
                        ForEach(nearbyLocations) { attachButton($0) }
                    }.directorRows()
                }
                Section("Save to Scout") {
                    ForEach(otherLocations) { attachButton($0) }
                    TextField("New location name", text: $name)
                    Button("Create location and attach") {
                        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        do {
                            media.location = try ScoutRepository.addLocation(
                                name: name, latitude: media.latitude, longitude: media.longitude, project: nil,
                                isPro: entitlement.isPro, context: context)
                            ReviewPrompt.shared.noteLocationSaved(context: context)
                            save()
                            name = ""
                        } catch ScoutError.limit { showPaywall = true } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    if let current = media.location { Text("Attached to \(current.name)").font(.caption) }
                }.directorRows()
                Section("Metadata") {
                    Text(verbatim: media.cameraName ?? "")
                    Text(media.captureTimeLabel)
                    if let lat = media.latitude, let lon = media.longitude {
                        Text(verbatim: "\(lat), \(lon)").monospacedDigit()
                    }
                    if let heading = media.heading { Text("Heading \(Int(heading))°").monospacedDigit() }
                    if let sun = media.sunElevation { Text("Sun elevation \(Int(sun))°").monospacedDigit() }
                }.directorRows()
                Group {
                    Button("Delete frame", role: .destructive) { confirmDelete = true }
                    Button("Save image to Photos") { Task { await saveToPhotos() } }
                    if photoSaved { Text("Image saved to Photos") }
                }.directorRows()
            }.directorList().sensoryFeedback(.success, trigger: media.location?.id).navigationTitle("Captured frame")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
                .confirmationDialog("Delete this frame?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        Haptics.warning()
                        let paths = [media.cleanRelativePath, media.annotatedRelativePath].compactMap { $0 }
                        context.delete(media)
                        do {
                            try context.save()
                            LocalFiles.remove(paths)
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }
                }
                .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("OK") { error = nil }
                } message: {
                    Text(error ?? "")
                }
        }.sheet(isPresented: $showPaywall) { PaywallView().directorAppearance() }
    }
    private func attachButton(_ location: ScoutLocation) -> some View {
        Button {
            media.location = location
            save()
        } label: {
            HStack {
                Text(location.name)
                Spacer()
                if let meters = distance(location) {
                    Text(ScoutDistance.label(meters)).font(.caption).monospacedDigit()
                }
                if media.location?.id == location.id { Image(systemName: "checkmark") }
            }
        }
    }
    private func distance(_ location: ScoutLocation) -> Double? {
        ScoutDistance.meters(from: media.latitude, media.longitude, to: location.latitude, location.longitude)
    }
    private var sortedLocations: [ScoutLocation] {
        locations.sorted { a, b in
            let (x, y) = (distance(a) ?? .infinity, distance(b) ?? .infinity)
            return x == y ? a.name < b.name : x < y
        }
    }
    private var nearbyLocations: [ScoutLocation] {
        Array(sortedLocations.prefix { (distance($0) ?? .infinity) <= ScoutDistance.nearbyRadius }.prefix(5))
    }
    private var otherLocations: [ScoutLocation] {
        let nearby = Set(nearbyLocations.map(\.id))
        return sortedLocations.filter { !nearby.contains($0.id) }
    }
    private func save() { do { try context.save() } catch { self.error = error.localizedDescription } }
    private func saveToPhotos() async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            error = String(localized: "Photo library access is off.")
            return
        }
        guard let path = annotated ? media.annotatedRelativePath : media.cleanRelativePath,
            let url = try? LocalFiles.url(path)
        else { return }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
            }
            photoSaved = true
        } catch { self.error = error.localizedDescription }
    }
}
