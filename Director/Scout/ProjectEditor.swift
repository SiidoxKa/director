import PhotosUI
import SwiftData
import SwiftUI

struct ProjectEditor: View {
    let project: ScoutProject?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var entitlement: EntitlementManager
    @State private var title = ""
    @State private var client = ""
    @State private var director = ""
    @State private var dp = ""
    @State private var producer = ""
    @State private var start = Date()
    @State private var end = Date()
    @State private var dates = false
    @State private var cover: PhotosPickerItem?
    @State private var coverData: Data?
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Project title", text: $title).accessibilityIdentifier("project-title")
                    TextField("Client / brand", text: $client)
                    TextField("Director", text: $director)
                    TextField("DP", text: $dp)
                    TextField("Producer", text: $producer)
                    Toggle("Planned shoot dates", isOn: $dates)
                    if dates {
                        DatePicker("Start", selection: $start, displayedComponents: .date)
                        DatePicker("End", selection: $end, in: start..., displayedComponents: .date)
                    }
                    PhotosPicker("Choose cover image", selection: $cover, matching: .images)
                    if let coverData, let image = UIImage(data: coverData) {
                        Image(uiImage: image).resizable().scaledToFit()
                    }
                }.directorRows()
            }.directorList().navigationTitle(project == nil ? "New project" : "Edit project")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }.disabled(
                            title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ).accessibilityIdentifier("save-project")
                    }
                }
                .task {
                    if let p = project {
                        title = p.title
                        client = p.client
                        director = p.director
                        dp = p.cinematographer
                        producer = p.producer
                        dates = p.shootStart != nil
                        start = p.shootStart ?? Date()
                        end = p.shootEnd ?? start
                    }
                }
                .task(id: cover) {
                    if let cover {
                        do { coverData = try await cover.loadTransferable(type: Data.self) } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
                .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                    Button("OK") { error = nil }
                } message: {
                    Text(error ?? "")
                }
        }
    }
    private func save() {
        var path: String?
        do {
            if project == nil,
                !FeatureAccess.canAddProject(
                    count: try context.fetchCount(FetchDescriptor<ScoutProject>()), isPro: entitlement.isPro)
            {
                throw ScoutError.limit
            }
            if let data = coverData, let image = UIImage(data: data),
                let normalized = ImageTools.jpeg(image, maxDimension: 1600)
            {
                path = try LocalFiles.write(normalized, extension: "jpg")
            }
            let p = project ?? ScoutProject(title: title)
            let old = p.coverRelativePath
            if project == nil { context.insert(p) }
            p.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            p.client = client
            p.director = director
            p.cinematographer = dp
            p.producer = producer
            p.shootStart = dates ? start : nil
            p.shootEnd = dates ? max(start, end) : nil
            if let path { p.coverRelativePath = path }
            try context.save()
            if path != nil, let old { LocalFiles.remove([old]) }
            Haptics.success()
            dismiss()
        } catch {
            if let path { LocalFiles.remove([path]) }
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}
@MainActor enum ImageTools {
    static func jpeg(_ image: UIImage, maxDimension: Double) -> Data? {
        let scale = min(1, maxDimension / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.jpegData(compressionQuality: 0.88)
    }
}
