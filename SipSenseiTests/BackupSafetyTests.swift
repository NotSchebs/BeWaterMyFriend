import SwiftData
import XCTest
@testable import SipSensei

/// Import safety (16 Dec 2026): a broken, oversized or newer backup is refused
/// before anything changes, and palettes are merged instead of replaced.
@MainActor
final class BackupSafetyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_000_000)  // Dec 2026

    private func file(drinks: [BackupFile.Drink]? = nil, settings: [String: BackupFile.SettingValue] = [:]) -> BackupFile {
        BackupFile(exportedAt: now, drinks: drinks ?? [drink()], presets: [], dayGoals: [
            .init(dayKey: "2026-12-15", goalML: 2000, isEstimate: false, maxTempC: -4),
        ], settings: settings)
    }

    private func drink(volume: Double = 250, at time: Date? = nil, caffeine: Double? = nil, name: String = "Water") -> BackupFile.Drink {
        var nutrients = Nutrients()
        nutrients.caffeineMg = caffeine
        return .init(timestamp: time ?? now.addingTimeInterval(-3600), name: name, category: "water", volumeML: volume,
                     alcoholPercent: nil, hydrationPercent: nil, powderGrams: nil, nutrientsPer100ml: nutrients,
                     source: "manual", barcode: nil, healthSyncID: nil, healthWrittenAt: nil)
    }

    private func decodes(_ file: BackupFile) throws -> BackupFile {
        try Backup.decode(Backup.encode(file), now: now)
    }

    private func assertInvalid(_ file: BackupFile, _ message: String, line: UInt = #line) throws {
        let data = try Backup.encode(file)
        XCTAssertThrowsError(try Backup.decode(data, now: now), message, line: line) { error in
            guard case BackupError.invalid = error else { return XCTFail("\(message): \(error)", line: line) }
        }
    }

    func testAGoodFilePasses() throws {
        // Cold days are allowed: temperatures may be below zero.
        XCTAssertEqual(try decodes(file()).drinks.count, 1)
    }

    func testUnusualButRealValuesPass() throws {
        // The editor has no upper limit, so a big typed amount must not block the whole backup.
        XCTAssertNoThrow(try decodes(file(drinks: [drink(volume: 50_000)])))
    }

    func testBrokenNumbersAreRefused() throws {
        try assertInvalid(file(drinks: [drink(volume: -250)]), "negative amount")
        try assertInvalid(file(drinks: [drink(caffeine: -1)]), "negative nutrient")
        var strong = drink()
        strong.alcoholPercent = 120
        try assertInvalid(file(drinks: [strong]), "alcohol over 100 %")
        var cheap = drink()
        cheap.price = -2
        try assertInvalid(file(drinks: [cheap]), "negative price")
    }

    func testImpossibleDatesAreRefused() throws {
        try assertInvalid(file(drinks: [drink(at: now.addingTimeInterval(7 * 86_400))]), "a week in the future")
        try assertInvalid(file(drinks: [drink(at: Date(timeIntervalSince1970: 0))]), "1970")
        var badDay = file()
        badDay.dayGoals = [.init(dayKey: "yesterday", goalML: 2000, isEstimate: false)]
        try assertInvalid(badDay, "a day key that isn't a date")
    }

    func testAbsurdTextIsRefused() throws {
        try assertInvalid(file(drinks: [drink(name: String(repeating: "x", count: 10_000))]), "a 10,000-letter name")
    }

    func testBrokenPalettesAreRefused() throws {
        try assertInvalid(file(settings: [SettingsKey.customPalettes: .text("not json")]), "unreadable palettes")
        let bad = DrinkPalette(id: "x", name: "Mine", colors: ["water": "#GGGGGG"])
        let text = String(decoding: try JSONEncoder().encode([bad]), as: UTF8.self)
        try assertInvalid(file(settings: [SettingsKey.customPalettes: .text(text)]), "a colour that isn't a colour")
    }

    func testNewerVersionSaysUpdateTheApp() throws {
        // A newer app may change the layout too, so the version is read before anything else.
        let data = Data(#"{"version": 99, "somethingNew": true}"#.utf8)
        XCTAssertThrowsError(try Backup.decode(data, now: now)) { error in
            XCTAssertEqual(error as? BackupError, .newerVersion)
        }
    }

    func testOversizedFileIsRefusedBeforeReading() {
        let data = Data(count: Backup.maxBytes + 1)
        XCTAssertThrowsError(try Backup.decode(data, now: now)) { error in
            XCTAssertEqual(error as? BackupError, .tooLarge)
        }
    }

    // MARK: Palettes are merged

    private func palette(_ id: String, _ name: String, water: String) -> DrinkPalette {
        DrinkPalette(id: id, name: name, colors: ["water": water])
    }

    func testPaletteMergeKeepsOwnAddsNewSkipsTwinsAndRenamesClashes() {
        let own = [palette("a", "Sea", water: "#0000FF"), palette("b", "Night", water: "#000033")]
        let incoming = [
            palette("a", "Sea", water: "#0000FF"),      // identical: skipped
            palette("c", "night", water: "#111111"),    // same name, other colours: renamed
            palette("b", "Forest walk", water: "#00FF00"),  // new, but its id is taken: new id
        ]
        let merged = DrinkPalette.merging(incoming, into: own)
        XCTAssertEqual(merged.count, 4)
        XCTAssertEqual(Array(merged.prefix(2)), own, "the phone's own palettes stay as they are")
        XCTAssertEqual(merged[2].name, "night (backup)")
        XCTAssertEqual(merged[3].name, "Forest walk")
        XCTAssertNotEqual(merged[3].id, "b")
        XCTAssertEqual(Set(merged.map(\.id)).count, 4, "ids stay unique")
        XCTAssertEqual(DrinkPalette.merging(incoming, into: merged), merged, "importing twice changes nothing")
    }

    func testImportMergesPalettesAndKeepsTheSelection() throws {
        let context = try ModelContext(ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                                      configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let mine = palette("mine", "Made after the backup", water: "#123456")
        defaults.set(String(decoding: try JSONEncoder().encode([mine]), as: UTF8.self), forKey: SettingsKey.customPalettes)
        defaults.set("mine", forKey: SettingsKey.selectedPalette)

        let old = palette("old", "From the backup", water: "#654321")
        let text = String(decoding: try JSONEncoder().encode([old]), as: UTF8.self)
        let backup = try decodes(file(settings: [SettingsKey.customPalettes: .text(text),
                                                SettingsKey.selectedPalette: .text("old")]))
        _ = try Backup.restore(backup, into: context, defaults: defaults)

        let saved = try JSONDecoder().decode([DrinkPalette].self,
                                             from: Data(XCTUnwrap(defaults.string(forKey: SettingsKey.customPalettes)).utf8))
        XCTAssertEqual(saved.map(\.name), ["Made after the backup", "From the backup"])
        XCTAssertEqual(defaults.string(forKey: SettingsKey.selectedPalette), "mine")
    }
}
