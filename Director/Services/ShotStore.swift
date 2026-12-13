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

// Missing keys fall back to defaults so shots saved by older versions still load.
// In an extension, so the memberwise initializer stays available.
extension Shot {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        framing = try c.decodeIfPresent(String.self, forKey: .framing) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        frameID = try c.decodeIfPresent(UUID.self, forKey: .frameID)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

@MainActor
final class ShotStore: ObservableObject {
    static let shared = ShotStore()
    @Published private(set) var shots: [UUID: [Shot]] = [:]
    // Set when a change could not be written; the location screen reports it.
    @Published var saveError: String?
    private let url: URL?
    // False while an existing file could not be read or set aside: it is never overwritten.
    private var writable = true

    init(url: URL? = nil) {
        self.url = url ?? Self.defaultURL()
        guard let file = self.url, FileManager.default.fileExists(atPath: file.path) else { return }
        guard let data = try? Data(contentsOf: file) else {
            writable = false
            return
        }
        do {
            shots = try JSONDecoder().decode([UUID: [Shot]].self, from: data)
        } catch {
            // Undecodable: keep the file under another name before anything writes here.
            writable = Self.setAside(file)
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
        guard let url else { return }
        do {
            guard writable else { throw CocoaError(.fileReadNoPermission) }
            let data = try JSONEncoder().encode(shots)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { saveError = error.localizedDescription }
    }
    // Moves an undecodable file to "<name>-unreadable-<UUID>.json" beside it. Returns false if
    // it could not be moved, so the original stays untouched.
    private static func setAside(_ file: URL) -> Bool {
        let name = file.deletingPathExtension().lastPathComponent + "-unreadable-" + UUID().uuidString + ".json"
        do {
            try FileManager.default.moveItem(
                at: file, to: file.deletingLastPathComponent().appendingPathComponent(name))
            return true
        } catch { return false }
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
