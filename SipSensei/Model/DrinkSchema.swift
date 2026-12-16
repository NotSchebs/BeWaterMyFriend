import Foundation
import SwiftData

// Version numbers for the database, so its structure can change safely.
//
// iOS recognises a database by a fingerprint of its structure, and only opens one
// whose fingerprint belongs to a version listed here. So ANY change to a stored
// field or table needs a new version, even adding one optional field: without it
// the app can't open existing databases (tested 2 Nov 2026).
//
// To change the structure:
// 1. Freeze the current version: copy its live models into its enum as nested
//    types (see `DrinkSchemaV1`) and list those in its `models`. Stored fields
//    only, exactly as they are. Never edit a frozen copy afterwards.
// 2. Change the live models and add the next version, which lists them.
// 3. Add the version to `schemas` and a stage to `stages`: `.lightweight` when
//    nothing needs converting (new optional field or table), else `.custom`.
//    A rename and a type change are rehearsed in `DatabaseRehearsalTests`: copy that pattern.
// 4. Save a new sample database for `DatabaseUpgradeTests`, and update the
//    expected structure there.
//
// Apple documentation:
// https://developer.apple.com/documentation/swiftdata/versionedschema
// https://developer.apple.com/documentation/swiftdata/schemamigrationplan

/// Frozen: the structure from before versions existed (until 2 Nov 2026).
nonisolated enum DrinkSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [DrinkEntry.self, DrinkPreset.self] }

    @Model
    final class DrinkEntry {
        var timestamp: Date = Date.distantPast
        var name: String = ""
        var categoryRaw: String = ""
        var volumeML: Double = 0
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsData: Data?
        var sourceRaw: String = ""
        var barcode: String?
        var modifiedAt: Date?
        var healthSyncID: UUID?
        var healthWrittenAt: Date?
        init() {}
    }

    @Model
    final class DrinkPreset {
        var name: String = ""
        var categoryRaw: String = ""
        var volumeML: Double = 0
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsData: Data?
        var isFavourite: Bool = false
        var starNumber: Int?
        var sortOrder: Int = 0
        var barcode: String?
        var inQuickLog: Bool?
        init() {}
    }
}

/// Frozen (11 Nov 2026). 2 Nov 2026: adds `DayGoal`, each day's own goal. Nothing
/// existing changed; the new table started empty and `DayGoalRecorder` fills it.
nonisolated enum DrinkSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [DrinkEntry.self, DrinkPreset.self, DayGoal.self] }

    @Model
    final class DrinkEntry {
        var timestamp: Date = Date.distantPast
        var name: String = ""
        var categoryRaw: String = ""
        var volumeML: Double = 0
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsData: Data?
        var sourceRaw: String = ""
        var barcode: String?
        var modifiedAt: Date?
        var healthSyncID: UUID?
        var healthWrittenAt: Date?
        init() {}
    }

    @Model
    final class DrinkPreset {
        var name: String = ""
        var categoryRaw: String = ""
        var volumeML: Double = 0
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsData: Data?
        var isFavourite: Bool = false
        var starNumber: Int?
        var sortOrder: Int = 0
        var barcode: String?
        var inQuickLog: Bool?
        init() {}
    }

    @Model
    final class DayGoal {
        @Attribute(.unique) var dayKey: String = ""
        var goalML: Double = 0
        var isEstimate: Bool = false
        var weightKg: Double?
        var workoutMinutes: Double?
        var workoutML: Double?
        var maxTempC: Double?
        var heatML: Double?
        var coldML: Double?
        init() {}
    }
}

/// The current version, so it lists the live models: freeze it before changing them.
/// 11 Nov 2026: an optional `price` on drinks and presets (money tracker). Old
/// drinks keep no price: spending counts from the day prices are set.
nonisolated enum DrinkSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [SipSensei.DrinkEntry.self, SipSensei.DrinkPreset.self, SipSensei.DayGoal.self]
    }
}

nonisolated enum DrinkMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [DrinkSchemaV1.self, DrinkSchemaV2.self, DrinkSchemaV3.self] }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: DrinkSchemaV1.self, toVersion: DrinkSchemaV2.self),
         .lightweight(fromVersion: DrinkSchemaV2.self, toVersion: DrinkSchemaV3.self)]
    }
}

enum DrinkDatabase {
    /// `groupContainer: .none` is essential: with an App Group in the entitlements,
    /// SwiftData would otherwise silently open a new, empty database in the shared
    /// folder, and the user's drinks would look gone (found 31 Oct, before release).
    static let storeConfiguration = ModelConfiguration(groupContainer: .none)

    /// The database's files, for saving a copy when it can't be opened.
    static func storeFiles(at url: URL = storeConfiguration.url) -> [URL] {
        [url, URL(fileURLWithPath: url.path + "-wal"), URL(fileURLWithPath: url.path + "-shm")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func makeContainer(configuration: ModelConfiguration = storeConfiguration) throws -> ModelContainer {
        try ModelContainer(for: Schema(versionedSchema: DrinkSchemaV3.self), migrationPlan: DrinkMigrationPlan.self,
                           configurations: configuration)
    }
}
