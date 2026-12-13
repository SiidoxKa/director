import Foundation
import SwiftData

enum DirectorSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [
            ScoutProject.self, ScoutLocation.self, ScoutMedia.self, ChecklistItem.self,
            VoiceMemo.self, SettingsProfile.self,
        ]
    }
}

enum DirectorMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [DirectorSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum Persistence {
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: DirectorSchemaV1.self)
        #if DEBUG
            let inMemory = inMemory || ProcessInfo.processInfo.arguments.contains("-director-ui-testing")
        #endif
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(
                "Director", schema: schema,
                isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        // Never silently fall back to an empty store when opening existing data fails.
        return try ModelContainer(
            for: schema, migrationPlan: DirectorMigrationPlan.self,
            configurations: [configuration])
    }
}
