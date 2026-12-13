import Foundation
import SwiftData
import SwiftUI

@MainActor
final class DirectorStore: ObservableObject {
    @Published private(set) var profile: SettingsProfile?
    @Published var saveError: String?
    // Retain the current lens/body across trips Home, as the former tabs did.
    // This is session state, not a new persistent model or a last-opened screen.
    var lastViewfinderSelection: (setup: CameraSetup, defaults: String)?
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
        do {
            if let existing = try context.fetch(FetchDescriptor<SettingsProfile>()).first {
                profile = existing
            } else {
                let created = SettingsProfile()
                context.insert(created)
                try context.save()
                profile = created
            }
        } catch { saveError = error.localizedDescription }
    }

    var locale: Locale {
        guard let raw = profile?.languageRaw, raw != "system" else {
            return Locale(identifier: Locale.preferredLanguages.first ?? Locale.current.identifier)
        }
        return Locale(identifier: raw)
    }

    func binding<Value>(_ path: ReferenceWritableKeyPath<SettingsProfile, Value>, fallback: Value) -> Binding<Value> {
        Binding(
            get: { self.profile?[keyPath: path] ?? fallback },
            set: { value in
                self.update { $0[keyPath: path] = value }
            })
    }

    func update(_ change: (SettingsProfile) -> Void) {
        guard let profile else { return }
        objectWillChange.send()
        change(profile)
        do { try context.save() } catch {
            context.rollback()
            saveError = error.localizedDescription
        }
    }
}
