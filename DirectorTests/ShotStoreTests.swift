import XCTest

@testable import Director

@MainActor
final class ShotStoreTests: XCTestCase {
    private func url() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString).json")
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
