import AppIntents
import StoreKit
import StoreKitTest
import SwiftData
import XCTest

@testable import Director

final class DirectorTests: XCTestCase {
    func testEntitlementsRejectRevokedExpiredUpgradedAndUnknownProducts() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(EntitlementPolicy.grantsPro(.init(productID: "pro.lifetime"), now: now))
        XCTAssertFalse(EntitlementPolicy.grantsPro(.init(productID: "pro.lifetime", revoked: true), now: now))
        XCTAssertFalse(EntitlementPolicy.grantsPro(.init(productID: "unknown"), now: now))
        XCTAssertFalse(EntitlementPolicy.grantsPro(.init(productID: "pro.yearly", expiration: now), now: now))
        XCTAssertFalse(
            EntitlementPolicy.grantsPro(
                .init(productID: "pro.monthly", upgraded: true, expiration: now.addingTimeInterval(60)), now: now))
        XCTAssertFalse(EntitlementPolicy.grantsPro(.init(productID: "pro.monthly"), now: now))
        XCTAssertTrue(
            EntitlementPolicy.grantsPro(
                .init(productID: "pro.yearly", expiration: now.addingTimeInterval(60)), now: now))
        XCTAssertTrue(
            EntitlementPolicy.grantsPro(
                .init(
                    productID: "pro.yearly", expiration: now.addingTimeInterval(-60),
                    verifiedGraceExpiration: now.addingTimeInterval(60)), now: now))
        XCTAssertFalse(
            EntitlementPolicy.grantsPro(
                .init(productID: "pro.yearly", expiration: now.addingTimeInterval(-60), verifiedGraceExpiration: now),
                now: now))
    }

    func testFreeLimitsAndProAccess() {
        XCTAssertTrue(FeatureAccess.canAddProject(count: 0, isPro: false))
        XCTAssertFalse(FeatureAccess.canAddProject(count: 1, isPro: false))
        XCTAssertTrue(FeatureAccess.canAddLocation(totalCount: 2, isPro: false))
        XCTAssertFalse(FeatureAccess.canAddLocation(totalCount: 3, isPro: false))
        XCTAssertTrue(FeatureAccess.canAddLocation(totalCount: 999, isPro: true))
        XCTAssertTrue(FeatureAccess.allowsCamera("sony-fx3", isPro: false))
        XCTAssertFalse(FeatureAccess.allowsCamera("custom", isPro: false))
        XCTAssertFalse(FeatureAccess.allowsAspect("1.85", isPro: false))
        XCTAssertTrue(FeatureAccess.allowsAspect("2.39", isPro: false))
        XCTAssertFalse(FeatureAccess.allowsLensSet("anamorphic", isPro: false))
        for feature in ProFeature.allCases {
            XCTAssertFalse(FeatureAccess.allows(feature, isPro: false))
            XCTAssertTrue(FeatureAccess.allows(feature, isPro: true))
        }
    }

    @MainActor func testProfileHasOneRecordAndPersistsAcrossStores() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let first = DirectorStore(context: container.mainContext)
        first.update {
            $0.companyName = "Test company"
            $0.nightMode = true
            $0.languageRaw = "fr"
        }
        let second = DirectorStore(context: ModelContext(container))
        XCTAssertEqual(second.profile?.companyName, "Test company")
        XCTAssertEqual(second.profile?.nightMode, true)
        XCTAssertEqual(second.locale.language.languageCode?.identifier, "fr")
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<SettingsProfile>()), 1)
    }

    @MainActor func testDiskRoundTripStoresMetadataAndRelationships() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("scout.store")
        let first = try Persistence.makeContainer(url: url)
        let project = ScoutProject(title: "Test shoot")
        let location = ScoutLocation(name: "Test location", project: project)
        location.latitude = 0
        location.longitude = 0
        location.status = .confirmed
        location.plannedShoot = Date(timeIntervalSince1970: 1_234_567)
        let frame = ScoutMedia(kind: .viewfinder, cleanRelativePath: "media/frame.jpg")
        frame.heading = 270
        frame.focalLength = 35
        frame.location = location
        let item = ChecklistItem(kind: .power)
        item.location = location
        item.notes = "Three-phase"
        let memo = VoiceMemo(relativePath: "audio/note.m4a", duration: 4)
        memo.location = location
        first.mainContext.insert(project)
        first.mainContext.insert(location)
        first.mainContext.insert(frame)
        first.mainContext.insert(item)
        first.mainContext.insert(memo)
        try first.mainContext.save()
        let second = try Persistence.makeContainer(url: url)
        let restored = try XCTUnwrap(second.mainContext.fetch(FetchDescriptor<ScoutLocation>()).first)
        XCTAssertEqual(restored.project?.title, "Test shoot")
        XCTAssertEqual(restored.latitude, 0)
        XCTAssertEqual(restored.status, .confirmed)
        XCTAssertEqual(restored.media.first?.focalLength, 35)
        XCTAssertEqual(restored.checklist.first?.notes, "Three-phase")
        XCTAssertEqual(restored.voiceMemos.first?.duration, 4)
    }

    @MainActor func testProjectDeletionKeepsLocationsAndLocationDeletionCascadesRecords() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let context = container.mainContext
        let project = ScoutProject(title: "Test")
        let location = ScoutLocation(name: "Test", project: project)
        let media = ScoutMedia(kind: .photo, cleanRelativePath: "photo.jpg")
        media.location = location
        let checklist = ChecklistItem(kind: .security)
        checklist.location = location
        let memo = VoiceMemo(relativePath: "memo.m4a", duration: 2)
        memo.location = location
        context.insert(project)
        context.insert(location)
        context.insert(media)
        context.insert(checklist)
        context.insert(memo)
        try context.save()
        context.delete(project)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScoutLocation>()), 1)
        XCTAssertNil(location.project)
        context.delete(location)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ScoutMedia>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ChecklistItem>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<VoiceMemo>()), 0)
    }
}

final class PurchaseIntegrationTests: XCTestCase {
    @MainActor func testStoreKitPurchasesCancellationPendingRestoreRefundAndExpiration() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Director", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.timeRate = .realTime
        session.locale = Locale(identifier: "en_US")
        session.storefront = "USA"
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }
        let manager = EntitlementManager()
        await manager.loadProducts()
        // The automatic initial load may already be in flight.
        for _ in 0..<40 where manager.products.count < 3 {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(Set(manager.products.map(\.id)), Set(EntitlementManager.productIDs))
        let lifetime = try XCTUnwrap(manager.products.first { $0.id == "pro.lifetime" })
        let yearly = try XCTUnwrap(manager.products.first { $0.id == "pro.yearly" })
        // Xcode 27 returns a comma decimal in its priceString on this Mac; displayPrice is correct.
        // The paywall deliberately uses StoreKit’s localized displayPrice, never a numeric formatter.
        XCTAssertEqual(lifetime.displayPrice, "$99.99")
        XCTAssertEqual(yearly.subscription?.introductoryOffer?.paymentMode, .freeTrial)
        // iOS 27.0 reports the trial as 1 week, iOS 27.1 as 7 days; both are seven days.
        let trial = try XCTUnwrap(yearly.subscription?.introductoryOffer)
        let trialDays = trial.period.value * (trial.period.unit == .week ? 7 : trial.period.unit == .day ? 1 : 0)
        XCTAssertEqual(trialDays * trial.periodCount, 7)
        XCTAssertTrue(manager.trialEligible)

        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        await manager.purchase(lifetime)
        XCTAssertFalse(manager.isPro)
        // Xcode 27 reports its synthetic cancellation as ASDServerErrorDomain 907.
        // Cancellation may show a retry notice in this simulator; it must not unlock access.
        try await session.setSimulatedError(nil, forAPI: .purchase)

        session.askToBuyEnabled = true
        await manager.purchase(lifetime)
        XCTAssertFalse(manager.isPro)
        if case .pending = manager.message {} else { XCTFail("Pending purchase must explain approval") }
        let pending = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        try await waitForAccess(manager, expected: true)
        session.askToBuyEnabled = false
        await manager.restore()
        XCTAssertTrue(manager.isPro)
        try session.refundTransaction(identifier: pending.identifier)
        try await waitForAccess(manager, expected: false)

        session.clearTransactions()
        await manager.purchase(yearly)
        XCTAssertTrue(manager.isPro)
        try session.expireSubscription(productIdentifier: "pro.yearly")
        let expired = try XCTUnwrap(session.allTransactions().last { $0.productIdentifier == "pro.yearly" })
        XCTAssertLessThanOrEqual(try XCTUnwrap(expired.expirationDate), Date())
        // Xcode's forced expiry changes the test receipt; sync it before checking currentEntitlements.
        // Real expiry-date checks are also covered by the deterministic policy test.
        await manager.restore()
        XCTAssertFalse(manager.isPro)

        let monthly = try XCTUnwrap(manager.products.first { $0.id == "pro.monthly" })
        await manager.purchase(monthly)
        XCTAssertTrue(manager.isPro)
        for transaction in session.allTransactions() {
            try session.refundTransaction(identifier: transaction.identifier)
        }
        try await waitForAccess(manager, expected: false)

        session.clearTransactions()
        let external = try await session.buyProduct(identifier: "pro.lifetime")
        try await waitForAccess(manager, expected: true)
        try session.refundTransaction(identifier: UInt(external.id))
        try await waitForAccess(manager, expected: false)
    }

    @MainActor private func waitForAccess(_ manager: EntitlementManager, expected: Bool) async throws {
        // Deliberately rely on Transaction.updates, not a direct refresh.
        for _ in 0..<100 {
            if manager.isPro == expected { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(manager.isPro, expected)
    }
}
