import Foundation
import SwiftData

@Model
final class ScoutProject {
    @Attribute(.unique) var id: UUID
    var title: String
    var client: String = ""
    var director: String = ""
    var cinematographer: String = ""
    var producer: String = ""
    var shootStart: Date?
    var shootEnd: Date?
    var coverRelativePath: String?
    var createdAt: Date
    // Project deletion returns reusable locations to the Library.
    @Relationship(deleteRule: .nullify, inverse: \ScoutLocation.project)
    var locations: [ScoutLocation] = []

    init(title: String) {
        id = UUID()
        self.title = title
        createdAt = Date()
    }
}
