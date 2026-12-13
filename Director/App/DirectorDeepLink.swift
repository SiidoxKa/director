import Foundation

// Links that open a place the app already has: the Home Screen widgets use them,
// and RootView handles them next to director://kit. Shared with the widget
// extension so both sides build the same URLs. Anything else is ignored.
//   director://viewfinder   director://sun   director://scout   director://scout/new
enum DirectorDeepLink: String, CaseIterable, Equatable, Sendable {
    case viewfinder, sun, scout, newLocation

    var url: URL {
        var components = URLComponents()
        components.scheme = "director"
        switch self {
        case .viewfinder: components.host = "viewfinder"
        case .sun: components.host = "sun"
        case .scout: components.host = "scout"
        case .newLocation:
            components.host = "scout"
            components.path = "/new"
        }
        return components.url ?? URL(fileURLWithPath: "/")
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == "director",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            components.user == nil, components.password == nil, components.port == nil,
            components.query == nil, components.fragment == nil,
            let host = components.host?.lowercased()
        else { return nil }
        // A trailing slash is the same link; any other path is unknown.
        let path = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        switch (host, path.lowercased()) {
        case ("viewfinder", ""): self = .viewfinder
        case ("sun", ""): self = .sun
        case ("scout", ""): self = .scout
        case ("scout", "/new"): self = .newLocation
        default: return nil
        }
    }
}
