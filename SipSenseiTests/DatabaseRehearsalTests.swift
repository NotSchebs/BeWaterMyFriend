import SwiftData
import XCTest

// A rehearsal of the hard kind of database change (16 Dec 2026), on a small practice
// model that has nothing to do with the real database: renaming a field and changing a
// field's type. The real versions only ever needed `.lightweight` stages; if a real
// change ever needs this, copy the pattern into `DrinkSchema.swift`.
//
// Apple documentation:
// https://developer.apple.com/documentation/swiftdata/migrationstage/custom(fromversion:toversion:willmigrate:didmigrate:)
// https://developer.apple.com/documentation/swiftdata/attribute(_:originalname:hashmodifier:)

/// Before: the amount stored as text.
nonisolated enum RehearsalSchemaA: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [RehearsalDrink.self] }

    @Model
    final class RehearsalDrink {
        var key: UUID
        var name: String
        var amountText: String
        init(key: UUID, name: String, amountText: String) {
            self.key = key
            self.name = name
            self.amountText = amountText
        }
    }
}

/// After: `name` renamed to `title` (a lightweight rename), and `amountText` replaced
/// by a number (needs converting, so a custom stage).
nonisolated enum RehearsalSchemaB: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [RehearsalDrink.self] }

    @Model
    final class RehearsalDrink {
        var key: UUID
        @Attribute(originalName: "name") var title: String
        var amountML: Double = 0
        init(key: UUID, title: String, amountML: Double) {
            self.key = key
            self.title = title
            self.amountML = amountML
        }
    }
}

nonisolated enum RehearsalMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [RehearsalSchemaA.self, RehearsalSchemaB.self] }

    /// The old values, read before the structure changes and written back after.
    /// Keyed by a stored id that never changes, never by name (names can repeat).
    nonisolated(unsafe) static var carried: [UUID: String] = [:]

    static var stages: [MigrationStage] {
        [.custom(fromVersion: RehearsalSchemaA.self, toVersion: RehearsalSchemaB.self,
                 willMigrate: { context in
                     let old = try context.fetch(FetchDescriptor<RehearsalSchemaA.RehearsalDrink>())
                     carried = Dictionary(uniqueKeysWithValues: old.map { ($0.key, $0.amountText) })
                 },
                 didMigrate: { context in
                     for drink in try context.fetch(FetchDescriptor<RehearsalSchemaB.RehearsalDrink>()) {
                         // Text that isn't a number becomes 0 instead of failing the whole upgrade.
                         drink.amountML = carried[drink.key].flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } ?? 0
                     }
                     try context.save()
                     carried = [:]
                 })]
    }
}

@MainActor
final class DatabaseRehearsalTests: XCTestCase {
    func testRenameAndTypeChangeKeepEveryValue() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("rehearsal.store")
        let water = UUID(), coffee = UUID(), odd = UUID()

        // An "old phone": saved to disk with version A, then closed.
        do {
            let old = try ModelContainer(for: Schema(versionedSchema: RehearsalSchemaA.self),
                                         configurations: ModelConfiguration(url: url))
            let context = ModelContext(old)
            context.insert(RehearsalSchemaA.RehearsalDrink(key: water, name: "Water", amountText: "500"))
            context.insert(RehearsalSchemaA.RehearsalDrink(key: coffee, name: "Coffee", amountText: "2,5"))
            context.insert(RehearsalSchemaA.RehearsalDrink(key: odd, name: "Water", amountText: "a glass"))
            try context.save()
        }

        // The "new app" opens it with version B and the migration plan.
        let new = try ModelContainer(for: Schema(versionedSchema: RehearsalSchemaB.self),
                                     migrationPlan: RehearsalMigrationPlan.self,
                                     configurations: ModelConfiguration(url: url))
        let drinks = try ModelContext(new).fetch(FetchDescriptor<RehearsalSchemaB.RehearsalDrink>())
        let byKey = Dictionary(uniqueKeysWithValues: drinks.map { ($0.key, $0) })
        XCTAssertEqual(drinks.count, 3, "nothing lost")
        XCTAssertEqual(byKey[water]?.title, "Water", "renamed field keeps its value")
        XCTAssertEqual(byKey[water]?.amountML, 500)
        XCTAssertEqual(byKey[coffee]?.amountML, 2.5)
        XCTAssertEqual(byKey[odd]?.title, "Water", "two drinks with the same name both survive")
        XCTAssertEqual(byKey[odd]?.amountML, 0, "unreadable text doesn't break the upgrade")
    }

    /// No stricter file protection than the iOS default ("until first unlock"):
    /// a stricter one would stop the widgets and the background Health writing
    /// from reading the data while the phone is locked.
    func testDataProtectionStaysAtTheIOSDefault() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for file in ["SipSensei/SipSensei.entitlements", "SipSenseiWidget/SipSenseiWidget.entitlements"] {
            let plist = try XCTUnwrap(NSDictionary(contentsOf: repo.appendingPathComponent(file)), file)
            let level = plist["com.apple.developer.default-data-protection"] as? String
            XCTAssert(level == nil || level == "NSFileProtectionCompleteUntilFirstUserAuthentication", "\(file): \(level ?? "")")
        }
    }
}
