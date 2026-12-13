import Foundation

enum ProFeature: CaseIterable {
    case allCameras, anamorphic, allAspects, customCamera
    case anyDateAndPlace, ar, reminders, weather, mapLines
    case unlimitedScouting, scoutMode, compare, brandedReports, photoZip
}

enum FeatureAccess {
    static let freeCameraIDs: Set<String> = ["sony-fx3", "arri-alexa-35"]
    static let freeAspectIDs: Set<String> = ["16:9", "2.39"]
    static let freeLensSetID = "spherical-primes"
    static func allows(_ feature: ProFeature, isPro: Bool) -> Bool { isPro }
    static func canAddProject(count: Int, isPro: Bool) -> Bool { isPro || count < 1 }
    // The three-location allowance is global, including the reusable Library.
    static func canAddLocation(totalCount: Int, isPro: Bool) -> Bool { isPro || totalCount < 3 }
    static func allowsCamera(_ id: String, isPro: Bool) -> Bool { isPro || freeCameraIDs.contains(id) }
    static func allowsAspect(_ id: String, isPro: Bool) -> Bool { isPro || freeAspectIDs.contains(id) }
    static func allowsLensSet(_ id: String, isPro: Bool) -> Bool { isPro || id == freeLensSetID }
}

struct EntitlementRecord {
    let productID: String
    var revoked = false
    var upgraded = false
    var expiration: Date?
    var verifiedGraceExpiration: Date?
}

enum EntitlementPolicy {
    static func grantsPro(_ record: EntitlementRecord, now: Date) -> Bool {
        guard EntitlementManager.productIDs.contains(record.productID), !record.revoked, !record.upgraded else {
            return false
        }
        if record.productID == "pro.lifetime" { return true }
        guard let expiration = record.expiration else { return false }
        return expiration > now || (record.verifiedGraceExpiration.map { $0 > now } ?? false)
    }
}
