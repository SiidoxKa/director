import XCTest

@testable import Director

final class ReviewGateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    private func ask(
        _ event: ReviewEvent, last: String? = nil, version: String = "1.0", firstUse: Date?, busy: Bool = false
    ) -> Bool {
        ReviewGate.shouldAsk(
            event: event, lastAskedVersion: last, currentVersion: version, firstUseDate: firstUse, now: now,
            isBusy: busy)
    }

    func testReportExportAfterThreeDaysAsks() {
        XCTAssertTrue(ask(.reportExported, firstUse: daysAgo(3)))
        XCTAssertTrue(ask(.reportExported, firstUse: daysAgo(40)))
    }

    func testNeverInTheFirstThreeDays() {
        XCTAssertFalse(ask(.reportExported, firstUse: daysAgo(2.99)))
        XCTAssertFalse(ask(.reportExported, firstUse: now))
        XCTAssertFalse(ask(.reportExported, firstUse: nil), "no first-use date yet means too early")
    }

    func testOnlyTheThirdLocationCounts() {
        XCTAssertFalse(ask(.locationSaved(total: 1), firstUse: daysAgo(10)))
        XCTAssertFalse(ask(.locationSaved(total: 2), firstUse: daysAgo(10)))
        XCTAssertTrue(ask(.locationSaved(total: 3), firstUse: daysAgo(10)))
        XCTAssertFalse(ask(.locationSaved(total: 4), firstUse: daysAgo(10)))
    }

    func testOncePerVersion() {
        XCTAssertFalse(ask(.reportExported, last: "1.0", version: "1.0", firstUse: daysAgo(10)))
        XCTAssertTrue(ask(.reportExported, last: "1.0", version: "1.1", firstUse: daysAgo(10)))
    }

    func testNeverOverASheetPaywallOrViewfinder() {
        XCTAssertFalse(ask(.reportExported, firstUse: daysAgo(10), busy: true))
        // A busy screen still leaves the moment worth keeping for later.
        XCTAssertTrue(
            ReviewGate.isWorthAsking(
                event: .reportExported, lastAskedVersion: nil, currentVersion: "1.0", firstUseDate: daysAgo(10),
                now: now))
    }

    @MainActor
    func testDisabledInTestRuns() {
        XCTAssertTrue(ReviewPrompt.isDisabled)
        let name = "review-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(daysAgo(10), forKey: ReviewGate.firstUseKey)
        ReviewPrompt.shared.note(.reportExported, defaults: defaults, now: now)
        XCTAssertNil(ReviewPrompt.shared.pending)
        ReviewPrompt.recordFirstUse(earliestWork: nil, defaults: defaults, now: now)
        XCTAssertEqual(defaults.object(forKey: ReviewGate.firstUseKey) as? Date, daysAgo(10))
    }
}
