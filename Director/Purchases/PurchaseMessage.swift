import SwiftUI

enum PurchaseMessage {
    case unavailable, offline, unverified, pending, failed, restored, noPurchases, restoreFailed
    var text: LocalizedStringKey {
        switch self {
        case .unavailable: "Some purchase options are unavailable. Try again later."
        case .offline: "Purchase options could not load. Check your connection and retry."
        case .unverified: "Apple could not verify the purchase. Pro has not been unlocked."
        case .pending: "Awaiting approval. Pro unlocks after Apple confirms your purchase."
        case .failed: "The purchase could not be completed. Please try again."
        case .restored: "Your Pro access has been restored."
        case .noPurchases: "No active Pro purchase was found for this Apple Account."
        case .restoreFailed: "Purchases could not be restored. Please try again."
        }
    }
}
