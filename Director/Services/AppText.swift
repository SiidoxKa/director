import Foundation

enum AppText {
    static func get(_ key: String, language: String) -> String {
        let code = Locale(identifier: language).language.languageCode?.identifier ?? "en"
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj"), let bundle = Bundle(path: path) else {
            return key
        }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}
