import SwiftData

// Version numbers for the database, so its structure can change safely later.
//
// Adding an optional field needs nothing here. A bigger change (renaming a field,
// changing a type, making one required) does:
// 1. Freeze the current structure: copy the models into `DrinkSchemaV1` as nested
//    types, because `models` below points at the live ones.
// 2. Add `DrinkSchemaV2`, list it in `schemas`, and add a stage that says how to
//    convert the old data.
// 3. Save a new sample database for `DatabaseUpgradeTests`.
//
// Apple documentation:
// https://developer.apple.com/documentation/swiftdata/versionedschema
// https://developer.apple.com/documentation/swiftdata/schemamigrationplan

/// The structure as of 31 Oct 2026: the same as before versions existed, so
/// existing databases simply open as Version 1. Nothing gets converted.
nonisolated enum DrinkSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [DrinkEntry.self, DrinkPreset.self] }
}

/// 2 Nov 2026: adds `DayGoal`, each day's own goal. Nothing existing changes;
/// the new table starts empty and `DayGoalRecorder` fills it.
nonisolated enum DrinkSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [DrinkEntry.self, DrinkPreset.self, DayGoal.self] }
}

nonisolated enum DrinkMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [DrinkSchemaV1.self, DrinkSchemaV2.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: DrinkSchemaV1.self, toVersion: DrinkSchemaV2.self)]
    }
}

enum DrinkDatabase {
    /// `groupContainer: .none` is essential: with an App Group in the entitlements,
    /// SwiftData would otherwise silently open a new, empty database in the shared
    /// folder, and the user's drinks would look gone (found 31 Oct, before release).
    static let storeConfiguration = ModelConfiguration(groupContainer: .none)

    static func makeContainer(configuration: ModelConfiguration = storeConfiguration) throws -> ModelContainer {
        try ModelContainer(for: Schema(versionedSchema: DrinkSchemaV2.self), migrationPlan: DrinkMigrationPlan.self,
                           configurations: configuration)
    }
}
