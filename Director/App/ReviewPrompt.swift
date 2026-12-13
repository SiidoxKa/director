import Foundation
import StoreKit
import SwiftData
import SwiftUI
import UIKit

// The App Store rating prompt (build 17), ported from Steady's ReviewPrompt. Director
// asks after a good moment: a PDF report exported, or the third location saved. At
// most once per app version, never in the first three days, never over a sheet, the
// paywall or the viewfinder, and never in test runs. iOS decides whether it appears.

enum ReviewEvent: Equatable {
    case reportExported
    // The total number of saved locations right after a save.
    case locationSaved(total: Int)
}

// Decides whether a good moment has come. Pure: no side effects.
enum ReviewGate {
    static let lastVersionKey = "director.review.lastVersion.v1"
    static let firstUseKey = "director.firstUse.v1"
    static let minimumDaysOfUse = 3

    // Whether the event is a good moment at all, before looking at the screen.
    static func isWorthAsking(
        event: ReviewEvent, lastAskedVersion: String?, currentVersion: String, firstUseDate: Date?, now: Date
    ) -> Bool {
        switch event {
        case .reportExported: break
        case .locationSaved(let total): guard total == 3 else { return false }
        }
        guard lastAskedVersion != currentVersion else { return false }
        guard let firstUseDate, now.timeIntervalSince(firstUseDate) >= Double(minimumDaysOfUse) * 86_400 else {
            return false
        }
        return true
    }

    static func shouldAsk(
        event: ReviewEvent, lastAskedVersion: String?, currentVersion: String, firstUseDate: Date?, now: Date,
        isBusy: Bool
    ) -> Bool {
        !isBusy
            && isWorthAsking(
                event: event, lastAskedVersion: lastAskedVersion, currentVersion: currentVersion,
                firstUseDate: firstUseDate, now: now)
    }
}

// Remembers a good moment until the screen is calm, then asks iOS for the rating sheet.
@MainActor
final class ReviewPrompt: ObservableObject {
    static let shared = ReviewPrompt()

    // A good moment waiting for the sheets on top to close.
    @Published private(set) var pending: ReviewEvent?

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    // Unit and UI test runs never ask.
    static var isDisabled: Bool { AppLock.isTestRun }

    // Saves the first-use date once. People who already have scouting work count from its
    // earliest date.
    static func recordFirstUse(earliestWork: Date?, defaults: UserDefaults = .standard, now: Date = Date()) {
        guard !isDisabled, defaults.object(forKey: ReviewGate.firstUseKey) == nil else { return }
        defaults.set(min(earliestWork ?? now, now), forKey: ReviewGate.firstUseKey)
    }

    // Called where the good moment happens; asking waits until nothing covers the app.
    func note(_ event: ReviewEvent, defaults: UserDefaults = .standard, now: Date = Date()) {
        guard !Self.isDisabled,
            ReviewGate.isWorthAsking(
                event: event, lastAskedVersion: defaults.string(forKey: ReviewGate.lastVersionKey),
                currentVersion: Self.currentVersion,
                firstUseDate: defaults.object(forKey: ReviewGate.firstUseKey) as? Date, now: now)
        else { return }
        pending = event
    }

    // After a location is saved: the third one is a good moment.
    func noteLocationSaved(context: ModelContext) {
        guard !Self.isDisabled, let total = try? context.fetchCount(FetchDescriptor<ScoutLocation>()) else { return }
        note(.locationSaved(total: total))
    }

    // Asks for a pending moment when the gate agrees. Returns whether it asked.
    @discardableResult
    func askIfPending(
        isBusy: Bool, defaults: UserDefaults = .standard, now: Date = Date(), requestReview: RequestReviewAction
    ) -> Bool {
        guard let event = pending, !Self.isDisabled else { return false }
        guard
            ReviewGate.shouldAsk(
                event: event, lastAskedVersion: defaults.string(forKey: ReviewGate.lastVersionKey),
                currentVersion: Self.currentVersion,
                firstUseDate: defaults.object(forKey: ReviewGate.firstUseKey) as? Date, now: now, isBusy: isBusy)
        else { return false }
        pending = nil
        defaults.set(Self.currentVersion, forKey: ReviewGate.lastVersionKey)
        requestReview()
        return true
    }

    // Whether something covers Home or the open tool: a sheet or alert, the paywall, the
    // viewfinder (the only landscape screen), or the app being off screen or locked.
    // `toolOpen` allows the one full-screen tool cover.
    static func screenIsBusy(toolOpen: Bool, locked: Bool) -> Bool {
        if locked || DirectorAppDelegate.orientationMask == .landscape { return true }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }),
            let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController
        else { return true }
        var depth = 0
        var controller = root.presentedViewController
        while let presented = controller {
            depth += 1
            controller = presented.presentedViewController
        }
        return depth > (toolOpen ? 1 : 0)
    }
}
