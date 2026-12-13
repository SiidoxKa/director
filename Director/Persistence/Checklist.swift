import Foundation
import SwiftData

enum ChecklistKind: String, Codable, CaseIterable {
    case power, truckParking, toilets, greenRoom, noise, mobileSignal
    case accessHours, loadIn, permits, fee, security
}

@Model
final class ChecklistItem {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var isChecked: Bool = false
    var notes: String = ""
    var measuredNoiseDBFS: Double?
    var location: ScoutLocation?
    init(kind: ChecklistKind) {
        id = UUID()
        kindRaw = kind.rawValue
    }
}
