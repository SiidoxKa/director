import Foundation

enum AppConfiguration {
    private static var values: [String: String] {
        guard let url = Bundle.main.url(forResource: "AppConfiguration", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let value = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
        else { return [:] }
        return value
    }
    static var privacyURL: URL? {
        guard let raw = values["PrivacyPolicyURL"], let url = URL(string: raw),
            url.scheme == "https", url.host != nil
        else { return nil }
        return url
    }
    static var termsURL: URL {
        URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    }
    static var supportURL: URL? {
        guard let email = values["SupportEmail"], email.contains("@"),
            !email.contains("\n"), !email.contains("\r")
        else { return nil }
        return URL(string: "mailto:\(email)")
    }
    static var canPurchase: Bool {
        #if DEBUG
            return true
        #else
            return privacyURL != nil
        #endif
    }
}
