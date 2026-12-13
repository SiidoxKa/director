import Foundation
import SwiftData

enum LocationStatus: String, Codable, CaseIterable { case option, confirmed, rejected }
enum LocationCategory: String, Codable, CaseIterable { case interior, exterior, both }

@Model
final class ScoutLocation {
    @Attribute(.unique) var id: UUID
    var name: String
    var address: String = ""
    // Optional coordinates distinguish an unknown pin from a real 0°, 0° pin.
    var latitude: Double?
    var longitude: Double?
    var timeZoneIdentifier: String = TimeZone.current.identifier
    var categoryRaw: String = LocationCategory.exterior.rawValue
    var type: String = ""
    var statusRaw: String = LocationStatus.option.rawValue
    var rating: Int = 0
    var plannedShoot: Date?
    var shootingHeading: Double?
    var contactName: String = ""
    var phone: String = ""
    var owner: String = ""
    var notes: String = ""
    var createdAt: Date
    var project: ScoutProject?
    @Relationship(deleteRule: .cascade, inverse: \ScoutMedia.location)
    var media: [ScoutMedia] = []
    @Relationship(deleteRule: .cascade, inverse: \ChecklistItem.location)
    var checklist: [ChecklistItem] = []
    @Relationship(deleteRule: .cascade, inverse: \VoiceMemo.location)
    var voiceMemos: [VoiceMemo] = []

    var status: LocationStatus {
        get { LocationStatus(rawValue: statusRaw) ?? .option }
        set { statusRaw = newValue.rawValue }
    }
    var category: LocationCategory {
        get { LocationCategory(rawValue: categoryRaw) ?? .exterior }
        set { categoryRaw = newValue.rawValue }
    }

    init(name: String, project: ScoutProject? = nil) {
        id = UUID()
        self.name = name
        self.project = project
        createdAt = Date()
    }
}
