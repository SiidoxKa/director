import Foundation

// An ordered shot for a location: what to shoot, how, and an optional link to a
// Viewfinder frame. Stored in its own JSON file beside the media folder, keyed
// by location ID, so the SwiftData customer store and its schema are untouched
// (adding an entity would change the V1 schema checksum and need a migration).
struct Shot: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var framing: String = ""
    var notes: String = ""
    var frameID: UUID?
    var done = false
    var createdAt = Date()
}

@MainActor
final class ShotStore: ObservableObject {
    static let shared = ShotStore()
    @Published private(set) var shots: [UUID: [Shot]] = [:]
    private let url: URL?

    init(url: URL? = nil) {
        self.url = url ?? Self.defaultURL()
        if let file = self.url, let data = try? Data(contentsOf: file),
            let saved = try? JSONDecoder().decode([UUID: [Shot]].self, from: data)
        {
            shots = saved
        }
    }

    func list(for location: UUID) -> [Shot] { shots[location] ?? [] }

    func add(_ title: String, framing: String = "", to location: UUID) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        shots[location, default: []].append(Shot(title: trimmed, framing: framing))
        persist()
    }
    func update(_ shot: Shot, in location: UUID) {
        guard let i = shots[location]?.firstIndex(where: { $0.id == shot.id }) else { return }
        shots[location]?[i] = shot
        persist()
    }
    func move(in location: UUID, from source: IndexSet, to destination: Int) {
        var list = list(for: location)
        let moving = source.sorted().map { list[$0] }
        for index in source.sorted(by: >) { list.remove(at: index) }
        let insertion = destination - source.filter { $0 < destination }.count
        list.insert(contentsOf: moving, at: max(0, min(list.count, insertion)))
        shots[location] = list
        persist()
    }
    func remove(at offsets: IndexSet, in location: UUID) {
        var list = list(for: location)
        for index in offsets.sorted(by: >) { list.remove(at: index) }
        shots[location] = list
        persist()
    }
    // Called when a location is deleted so its shots go with it.
    func removeAll(for location: UUID) {
        guard shots.removeValue(forKey: location) != nil else { return }
        persist()
    }

    private func persist() {
        guard let url, let data = try? JSONEncoder().encode(shots) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    private static func defaultURL() -> URL? {
        #if DEBUG
            // UI tests use the in-memory SwiftData store; keep their shots out of real data too.
            if ProcessInfo.processInfo.arguments.contains("-director-ui-testing") {
                return FileManager.default.temporaryDirectory.appendingPathComponent("director-ui-test-shots.json")
            }
        #endif
        guard
            let base = try? FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        else { return nil }
        return base.appendingPathComponent("Shots.json")
    }
}
