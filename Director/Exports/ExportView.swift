import SwiftData
import SwiftUI

struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
struct ExportView: View {
    let locations: [ScoutLocation]
    let project: ScoutProject?
    @EnvironmentObject private var entitlement: EntitlementManager
    @EnvironmentObject private var store: DirectorStore
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var progress = ""
    @State private var error: String?
    @State private var share: ShareFile?
    @State private var paywall = false
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Text("\(locations.count) locations").monospacedDigit()
                    Button("Create PDF report") { Task { await pdf() } }.disabled(busy || locations.isEmpty)
                    Button {
                        if entitlement.isPro { Task { await zip() } } else { paywall = true }
                    } label: {
                        Label("Export all photos as ZIP", systemImage: entitlement.isPro ? "doc.zipper" : "lock")
                    }.disabled(busy || locations.isEmpty)
                    if !entitlement.isPro {
                        Text("Free reports include a watermark. Pro adds your company logo and shoot-day light data.")
                            .font(
                                .caption)
                    }
                    if busy {
                        ProgressView()
                        Text(LocalizedStringKey(progress))
                    }
                }.directorRows()
            }.directorList().navigationTitle("Export scout report").toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.disabled(busy) }
            }
            .sheet(item: $share) { ShareSheet(url: $0.url) }
            .sheet(isPresented: $paywall) { PaywallView().directorAppearance() }
            .alert("Export failed", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DirectorShare-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func pdf() async {
        busy = true
        progress = "Preparing report…"
        defer { busy = false }
        do {
            var snapshots: [ReportLocation] = []
            for location in locations {
                var map: Data?
                if let lat = location.latitude, let lon = location.longitude {
                    map = await ReportData.map(
                        latitude: lat, longitude: lon, date: location.plannedShoot ?? Date(), lines: entitlement.isPro)
                }
                snapshots.append(ReportData.location(location, map: map, language: store.locale.identifier))
            }
            let profile = store.profile
            var identity = ReportIdentity(
                company: profile?.companyName ?? "", person: profile?.personName ?? "", logo: profile?.logoData,
                isPro: entitlement.isPro, title: project?.title ?? locations.first?.name ?? "Director",
                crew: [project?.client, project?.director, project?.cinematographer, project?.producer].enumerated()
                    .compactMap { index, value in
                        guard let value, !value.isEmpty else { return nil as String? }
                        return AppText.get(
                            ["Client / brand", "Director", "DP", "Producer"][index], language: store.locale.identifier)
                            + ": " + value
                    }.joined(separator: " · ")
                    + (project?.shootStart.map {
                        "\n" + AppText.get("Planned shoot dates", language: store.locale.identifier) + ": "
                            + $0.formatted(date: .abbreviated, time: .omitted) + " – "
                            + (project?.shootEnd ?? $0).formatted(date: .abbreviated, time: .omitted)
                    } ?? ""), coverPath: project?.coverRelativePath)
            identity.language = store.locale.identifier
            let url = try folder().appendingPathComponent("Scout-report.pdf")
            let data = snapshots
            try await Task.detached(priority: .userInitiated) {
                try ScoutPDF.write(locations: data, identity: identity, to: url)
            }.value
            share = ShareFile(url: url)
            // A finished report is a good moment to ask for a rating, once the sheets close.
            ReviewPrompt.shared.note(.reportExported)
        } catch { self.error = error.localizedDescription }
    }
    private func zip() async {
        busy = true
        progress = "Packing photos…"
        defer { busy = false }
        do {
            let folder = try folder()
            var entries: [StoredZip.Entry] = []
            var metadata: [[String: String]] = []
            var index = 0
            for location in locations {
                for media in location.media {
                    index += 1
                    let name = "\(index)-clean.jpg"
                    entries.append(.init(name: name, url: try LocalFiles.url(media.cleanRelativePath)))
                    if let path = media.annotatedRelativePath {
                        entries.append(.init(name: "\(index)-metadata.jpg", url: try LocalFiles.url(path)))
                    }
                    metadata.append([
                        "file": name, "location": location.name,
                        "capturedAt": media.capturedAt == .distantPast ? "" : media.capturedAt.ISO8601Format(),
                        "latitude": media.latitude.map { String($0) } ?? "",
                        "longitude": media.longitude.map { String($0) } ?? "",
                        "heading": media.heading.map { String($0) } ?? "", "camera": media.cameraName ?? "",
                        "lens": media.lensName ?? "",
                        "focalLengthMM": media.focalLength.map { String($0) } ?? "",
                        "aspectRatio": media.aspectRatio.map { String($0) } ?? "",
                        "anamorphicSqueeze": media.anamorphicSqueeze.map { String($0) } ?? "",
                        "tilt": media.tilt.map { String($0) } ?? "",
                        "sunAzimuth": media.sunAzimuth.map { String($0) } ?? "",
                        "sunElevation": media.sunElevation.map { String($0) } ?? "",
                    ])
                }
            }
            let info = folder.appendingPathComponent("metadata.json")
            try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys]).write(to: info)
            entries.append(.init(name: "metadata.json", url: info))
            let url = folder.appendingPathComponent("Scout-photos.zip")
            let files = entries
            try await Task.detached(priority: .userInitiated) { try StoredZip.write(files, to: url) }.value
            share = ShareFile(url: url)
        } catch { self.error = error.localizedDescription }
    }
}
