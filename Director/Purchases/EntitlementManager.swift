import Combine
import Foundation
import StoreKit

@MainActor
final class EntitlementManager: ObservableObject {
    nonisolated static let productIDs = ["pro.monthly", "pro.yearly", "pro.lifetime"]
    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var checkedAccess = false
    @Published private(set) var isLoading = false
    @Published private(set) var isPurchasing = false
    @Published private(set) var trialEligible = false
    @Published var message: PurchaseMessage?
    private var updates: Task<Void, Never>?
    private var refreshGeneration = 0

    init(startAutomatically: Bool = true) {
        guard startAutomatically else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled, let self else { return }
                guard case .verified(let transaction) = result,
                    Self.productIDs.contains(transaction.productID)
                else { continue }
                await transaction.finish()
                await self.refreshAfterPurchase(transaction)
            }
        }
        Task { [weak self] in
            await self?.refreshAccess()
            await self?.loadProducts()
        }
    }
    deinit { updates?.cancel() }

    func refreshAccess() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                Self.productIDs.contains(transaction.productID)
            else { continue }
            var record = EntitlementRecord(
                productID: transaction.productID,
                revoked: transaction.revocationDate != nil, upgraded: transaction.isUpgraded,
                expiration: transaction.expirationDate)
            if let expiration = record.expiration, expiration <= Date(),
                let group = transaction.subscriptionGroupID,
                let statuses = try? await Product.SubscriptionInfo.status(for: group)
            {
                for status in statuses where status.state == .inGracePeriod {
                    if case .verified(let graceTransaction) = status.transaction,
                        graceTransaction.id == transaction.id,
                        graceTransaction.revocationDate == nil,
                        case .verified(let renewal) = status.renewalInfo
                    {
                        record.verifiedGraceExpiration = renewal.gracePeriodExpirationDate
                    }
                }
            }
            active = active || EntitlementPolicy.grantsPro(record, now: Date())
        }
        guard generation == refreshGeneration else { return }
        isPro = active
        checkedAccess = true
    }

    private func refreshAfterPurchase(_ transaction: Transaction) async {
        let shouldGrant = EntitlementPolicy.grantsPro(
            EntitlementRecord(
                productID: transaction.productID, revoked: transaction.revocationDate != nil,
                upgraded: transaction.isUpgraded, expiration: transaction.expirationDate), now: Date())
        // StoreKit can deliver a verified purchase just before its local entitlement sequence updates.
        for attempt in 0..<10 {
            await refreshAccess()
            if !shouldGrant || isPro || Task.isCancelled { return }
            if attempt < 9 { try? await Task.sleep(for: .milliseconds(100)) }
        }
    }

    func loadProducts() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let fetched = try await Product.products(for: Self.productIDs)
            products = Self.productIDs.compactMap { id in fetched.first { $0.id == id } }
            if let yearly = products.first(where: { $0.id == "pro.yearly" }), let subscription = yearly.subscription {
                trialEligible =
                    await subscription.isEligibleForIntroOffer
                    && subscription.introductoryOffer?.paymentMode == .freeTrial
            } else {
                trialEligible = false
            }
            message = products.count == Self.productIDs.count ? nil : .unavailable
        } catch { message = .offline }
    }

    func purchase(_ product: Product) async {
        guard !isPurchasing, Self.productIDs.contains(product.id) else { return }
        isPurchasing = true
        message = nil
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    message = .unverified
                    return
                }
                await transaction.finish()
                await refreshAfterPurchase(transaction)
                await loadProducts()
            case .pending: message = .pending
            case .userCancelled: break
            @unknown default: message = .failed
            }
        } catch StoreKitError.userCancelled {
            // Cancellation does not change access or show a failure.
        } catch { message = .failed }
    }

    func restore() async {
        guard !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshAccess()
            await loadProducts()
            message = isPro ? .restored : .noPurchases
        } catch { message = .restoreFailed }
    }
}
