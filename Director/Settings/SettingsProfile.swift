import Foundation
import SwiftData

enum UnitSystem: String, CaseIterable { case metric, imperial }
enum AppLanguage: String, CaseIterable { case system, en, fr }

@Model
final class SettingsProfile {
    @Attribute(.unique) var key: String = "profile"
    var personName: String = ""
    var companyName: String = ""
    @Attribute(.externalStorage) var logoData: Data?
    var unitsRaw: String = UnitSystem.metric.rawValue
    var defaultCameraID: String = "sony-fx3"
    var defaultAspectID: String = "16:9"
    var nightMode: Bool = false
    var languageRaw: String = AppLanguage.system.rawValue
    init() {}
}
