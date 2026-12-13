import XCTest

@testable import Director

@MainActor
final class ShotStoreTests: XCTestCase {
    private func url() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString).json")
    }
    // Files the store set aside beside `file` because they could not be decoded.
    private func setAside(_ file: URL) -> [URL] {
        let prefix = file.deletingPathExtension().lastPathComponent + "-unreadable-"
        let folder = file.deletingLastPathComponent()
        return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
    }

    func testShotsWithMissingKeysLoadWithDefaults() throws {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        let a = UUID()
        let frame = UUID()
        // The store's file shape: [location, [shots], ...]. Shots from older versions or
        // edited by hand may lack keys; each falls back to its default.
        let json = """
            ["\(a.uuidString)", [{"title": "Wide"}, {"title": "Close", "done": true, "frameID": "\(frame.uuidString)"}, {}]]
            """
        try Data(json.utf8).write(to: file)
        let store = ShotStore(url: file)
        let shots = store.list(for: a)
        XCTAssertEqual(shots.map(\.title), ["Wide", "Close", ""])
        XCTAssertEqual(shots[0].framing, "")
        XCTAssertEqual(shots[0].notes, "")
        XCTAssertFalse(shots[0].done)
        XCTAssertNil(shots[0].frameID)
        XCTAssertTrue(shots[1].done)
        XCTAssertEqual(shots[1].frameID, frame)
        XCTAssertEqual(Set(shots.map(\.id)).count, 3)
        // A decodable file is not set aside, and the next save keeps every shot.
        XCTAssertTrue(setAside(file).isEmpty)
        store.add("Insert", to: a)
        XCTAssertNil(store.saveError)
        XCTAssertEqual(ShotStore(url: file).list(for: a).map(\.title), ["Wide", "Close", "", "Insert"])
    }

    func testUndecodableFileIsSetAsideBeforeAnyWrite() throws {
        let file = url()
        let corrupt = Data("{ not shots".utf8)
        try corrupt.write(to: file)
        defer { for item in [file] + setAside(file) { try? FileManager.default.removeItem(at: item) } }
        let a = UUID()
        let store = ShotStore(url: file)
        XCTAssertTrue(store.list(for: a).isEmpty)
        let kept = setAside(file)
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(try Data(contentsOf: kept[0]), corrupt)
        // New shots then save normally without touching the preserved copy.
        store.add("New shot", to: a)
        XCTAssertNil(store.saveError)
        XCTAssertEqual(ShotStore(url: file).list(for: a).map(\.title), ["New shot"])
        XCTAssertEqual(try Data(contentsOf: kept[0]), corrupt)
    }

    func testUnreadableFileIsNeverOverwritten() throws {
        let file = url()
        let a = UUID()
        let writer = ShotStore(url: file)
        writer.add("Keep me", to: a)
        let original = try Data(contentsOf: file)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
            try? FileManager.default.removeItem(at: file)
        }
        let store = ShotStore(url: file)
        store.add("Would replace", to: a)
        XCTAssertNotNil(store.saveError)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        XCTAssertEqual(try Data(contentsOf: file), original)
        XCTAssertTrue(setAside(file).isEmpty)
    }

    func testShotsPersistReorderAndDeleteWithTheirLocation() {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        let a = UUID()
        let b = UUID()
        let store = ShotStore(url: file)
        store.add("Wide establishing", framing: "WS · 24 mm", to: a)
        store.add("  Close on hands ", to: a)
        store.add("   ", to: a)
        store.add("Street at dusk", to: b)
        XCTAssertEqual(store.list(for: a).map(\.title), ["Wide establishing", "Close on hands"])
        store.move(in: a, from: IndexSet(integer: 1), to: 0)
        XCTAssertEqual(store.list(for: a).map(\.title), ["Close on hands", "Wide establishing"])
        var shot = store.list(for: a)[1]
        shot.done = true
        shot.notes = "Golden hour"
        store.update(shot, in: a)
        let reopened = ShotStore(url: file)
        XCTAssertEqual(reopened.list(for: a).map(\.title), ["Close on hands", "Wide establishing"])
        XCTAssertTrue(reopened.list(for: a)[1].done)
        XCTAssertEqual(reopened.list(for: a)[1].framing, "WS · 24 mm")
        reopened.removeAll(for: a)
        XCTAssertTrue(ShotStore(url: file).list(for: a).isEmpty)
        XCTAssertEqual(ShotStore(url: file).list(for: b).count, 1)
    }

    func testMoveToEndAndRemoveOffsets() {
        let file = url()
        defer { try? FileManager.default.removeItem(at: file) }
        let a = UUID()
        let store = ShotStore(url: file)
        for title in ["1", "2", "3", "4"] { store.add(title, to: a) }
        store.move(in: a, from: IndexSet(integer: 0), to: 4)
        XCTAssertEqual(store.list(for: a).map(\.title), ["2", "3", "4", "1"])
        store.remove(at: IndexSet([0, 2]), in: a)
        XCTAssertEqual(store.list(for: a).map(\.title), ["3", "1"])
    }
}
