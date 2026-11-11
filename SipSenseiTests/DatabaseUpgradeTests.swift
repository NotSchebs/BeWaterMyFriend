import SwiftData
import XCTest
@testable import SipSensei

/// `Fixtures/DrinksV1.store` was saved with the app as it was before database
/// versions existed, like the databases on real phones. If a future change can't
/// open it or loses something, this fails before it ever reaches a phone.
@MainActor
final class DatabaseUpgradeTests: XCTestCase {
    private func openSample(_ name: String = "DrinksV1") throws -> (ModelContainer, URL) {
        let bundle = Bundle(for: Self.self)
        let source = try XCTUnwrap(bundle.url(forResource: name, withExtension: "store")
                                   ?? bundle.url(forResource: name, withExtension: "store", subdirectory: "Fixtures"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("default.store")
        try FileManager.default.copyItem(at: source, to: url)
        return (try DrinkDatabase.makeContainer(configuration: ModelConfiguration(url: url)), url)
    }

    func testOldDatabaseOpensWithEverythingInIt() throws {
        let (container, _) = try openSample()
        let context = ModelContext(container)
        let entries = try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        XCTAssertEqual(entries.map(\.name), ["Coffee", "Water", "Beer", "Electrolytes"])

        let coffee = entries[0]
        XCTAssertEqual(coffee.category, .coffee)
        XCTAssertEqual(coffee.volumeML, 250)
        XCTAssertEqual(coffee.nutrientsPer100ml.caffeineMg, 40)
        XCTAssertEqual(coffee.nutrientsPer100ml.sugarG, 1.5)
        XCTAssertEqual(coffee.source, .preset)
        XCTAssertEqual(coffee.healthSyncID, UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
        XCTAssertNotNil(coffee.healthWrittenAt, "or everything would be written to Health twice")

        XCTAssertNil(entries[1].nutrientsPer100ml.caffeineMg, "unknown stays unknown, not 0")
        XCTAssertEqual(entries[2].alcoholPercent, 5)
        XCTAssertEqual(entries[2].hydrationPercent, 80)
        XCTAssertEqual(entries[3].powderGrams, 8)
        XCTAssertEqual(entries[3].barcode, "7610000000017")

        let presets = try context.fetch(FetchDescriptor<DrinkPreset>(sortBy: [SortDescriptor(\.sortOrder)]))
        XCTAssertEqual(presets.map(\.name), ["Glass of water", "Hidden", "Old favourite"])
        XCTAssertEqual(presets[0].starNumber, 1)
        XCTAssertFalse(presets[1].isInQuickLog)
        XCTAssertEqual(presets[1].barcode, "7610097111072")
        XCTAssertTrue(presets[2].isFavourite, "still waiting for its one-time move to a numbered star")
    }

    /// Old ★ and favourites become the Quick log's top spots, so the widgets keep their drinks.
    func testOldStarsMoveToTheTopOfTheQuickLog() throws {
        let (container, _) = try openSample()
        let context = ModelContext(container)
        let presets = try context.fetch(FetchDescriptor<DrinkPreset>())
        XCTAssertTrue(DrinkStars.migrateToPositions(presets))
        XCTAssertEqual(DrinkStars.starred(presets).map(\.name), ["Glass of water", "Old favourite"])
        XCTAssertFalse(presets.first { $0.name == "Hidden" }?.isInQuickLog ?? true, "never starred: stays hidden")
    }

    /// `DrinksV2.store` was saved with version 2, like real phones since 2 Nov 2026.
    func testVersion2DatabaseOpensWithEverythingInIt() throws {
        let (container, _) = try openSample("DrinksV2")
        let context = ModelContext(container)
        let entries = try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        XCTAssertEqual(entries.map(\.name), ["Coffee", "Beer"])
        XCTAssertEqual(entries[0].nutrientsPer100ml.caffeineMg, 40)
        XCTAssertEqual(entries[0].healthSyncID, UUID(uuidString: "22222222-2222-2222-2222-222222222222"))
        XCTAssertEqual(entries[1].alcoholPercent, 5)

        let presets = try context.fetch(FetchDescriptor<DrinkPreset>())
        XCTAssertEqual(presets.first?.starNumber, 1)
        XCTAssertEqual(presets.first?.isInQuickLog, false)

        let goals = try context.fetch(FetchDescriptor<DayGoal>(sortBy: [SortDescriptor(\.dayKey)]))
        XCTAssertEqual(goals.map(\.goalML), [3300, 2500])
        XCTAssertEqual(goals[0].weightKg, 72)
        XCTAssertEqual(goals[0].workoutMinutes, 60)
        XCTAssertEqual(goals[0].maxTempC, 31)
        XCTAssertTrue(goals[0].isEstimate)
    }

    /// Version 3 (11 Nov 2026): prices. A version-2 database opens with no prices,
    /// keeps everything, and a price set afterwards survives a restart.
    func testVersion2DatabaseGetsEmptyPrices() throws {
        var (container, url) = try openSample("DrinksV2")
        var context = ModelContext(container)
        let entries = try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        XCTAssertEqual(entries.map(\.name), ["Coffee", "Beer"])
        XCTAssertEqual(entries.map(\.price), [nil, nil], "old drinks have no price: they count from now on")
        let preset = try XCTUnwrap(context.fetch(FetchDescriptor<DrinkPreset>()).first)
        XCTAssertNil(preset.price)
        preset.price = 4.5
        entries[0].price = 3.2
        try context.save()

        container = try DrinkDatabase.makeContainer(configuration: ModelConfiguration(url: url))
        context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DrinkPreset>()).first?.price, 4.5)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)])).first?.price, 3.2)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DayGoal>()), 2)
    }

    /// `DrinksV3.store` was saved with version 3, like real phones since 11 Nov 2026.
    func testVersion3DatabaseOpensWithPrices() throws {
        let (container, _) = try openSample("DrinksV3")
        let context = ModelContext(container)
        let entries = try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        XCTAssertEqual(entries.map(\.name), ["Coffee to go", "Water"])
        XCTAssertEqual(entries.map(\.price), [4.2, nil])
        XCTAssertEqual(entries[0].caffeineMg, 120, accuracy: 0.001)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DrinkPreset>()).first?.price, 4.2)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DayGoal>()).first?.goalML, 2600)
    }

    /// Version 2: the old database gets the new table, empty, and it works.
    func testOldDatabaseGetsAnEmptyDayGoalTable() throws {
        var (container, url) = try openSample()
        var context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DayGoal>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DrinkEntry>()), 4)
        context.insert(DayGoal(dayKey: "2026-11-02", goalML: 2500, isEstimate: false))
        try context.save()

        container = try DrinkDatabase.makeContainer(configuration: ModelConfiguration(url: url))
        context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DayGoal>()).first?.goalML, 2500)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DrinkEntry>()), 4)
    }

    func testUpgradedDatabaseKeepsWorkingAcrossRestarts() throws {
        var (container, url) = try openSample()
        var context = ModelContext(container)
        context.insert(DrinkEntry(name: "New", category: .water, volumeML: 100))
        try context.save()

        container = try DrinkDatabase.makeContainer(configuration: ModelConfiguration(url: url))
        context = ModelContext(container)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<DrinkEntry>()), 5)
    }

    /// A reminder, not a rule against changes: when this fails, a field changed.
    /// Any change, even a new optional field, needs a new schema version first
    /// (see `DrinkSchema.swift`), or real phones couldn't open their database.
    func testDatabaseStructureDidNotChangeByAccident() {
        let schema = Schema(versionedSchema: DrinkSchemaV3.self)
        let found = Dictionary(uniqueKeysWithValues: schema.entities.map { entity in
            (entity.name, (entity.attributes.map(\.name) + entity.relationships.map(\.name)).sorted())
        })
        XCTAssertEqual(found["DrinkEntry"], ["alcoholPercent", "barcode", "categoryRaw", "healthSyncID", "healthWrittenAt",
                                             "hydrationPercent", "modifiedAt", "name", "nutrientsData", "powderGrams",
                                             "price", "sourceRaw", "timestamp", "volumeML"])
        XCTAssertEqual(found["DrinkPreset"], ["alcoholPercent", "barcode", "categoryRaw", "hydrationPercent", "inQuickLog",
                                              "isFavourite", "name", "nutrientsData", "powderGrams", "price", "sortOrder",
                                              "starNumber", "volumeML"])
        XCTAssertEqual(found["DayGoal"], ["coldML", "dayKey", "goalML", "heatML", "isEstimate", "maxTempC", "weightKg",
                                          "workoutML", "workoutMinutes"])
    }

    func testStoreFilesOnlyListsWhatExists() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent("default.store")
        XCTAssertEqual(DrinkDatabase.storeFiles(at: store), [])
        try Data().write(to: store)
        try Data().write(to: URL(fileURLWithPath: store.path + "-wal"))
        XCTAssertEqual(DrinkDatabase.storeFiles(at: store).map(\.lastPathComponent), ["default.store", "default.store-wal"])
    }
}
