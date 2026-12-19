import SwiftData
import XCTest
@testable import SipSensei

/// The backup format is a public spec (docs/backup-format.md) that another app, such as a
/// future Android version, writes and reads (step 9, 19 Dec 2026). These tests fail when the
/// code and the spec drift apart, or when a field name would change.
@MainActor
final class BackupFormatTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-16T12:00:00Z")!

    private var spec: String {
        get throws {
            let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            return try String(contentsOf: repo.appending(path: "docs/backup-format.md"), encoding: .utf8)
        }
    }

    /// Backticked names in the part of the spec that starts with `heading`, up to the next `## `.
    private func names(under heading: String) throws -> Set<String> {
        let text = try spec
        guard let start = text.range(of: heading) else { XCTFail("no \(heading) in the spec"); return [] }
        let rest = text[start.upperBound...]
        let section = rest.range(of: "\n## ").map { rest[..<$0.lowerBound] } ?? rest
        return Set(section.matches(of: /`([A-Za-z0-9]+)`/).map { String($0.1) })
    }

    func testSpecListsEverySettingTheAppWrites() throws {
        let missing = Set(Backup.settingKeys).subtracting(try names(under: "## Settings"))
        XCTAssertEqual(missing, [], "add these to docs/backup-format.md › Settings")
    }

    func testSpecListsExactlyTheAppsCategories() throws {
        let line = try spec.split(separator: "\n").first { $0.hasPrefix("| `category`") } ?? ""
        let inSpec = Set(String(line).matches(of: /`([a-zA-Z]+)`/).map { String($0.1) }).subtracting(["category", "other"])
        let inApp = Set(DrinkCategory.allCases.map(\.rawValue)).subtracting(["other"])
        XCTAssertEqual(inSpec, inApp)
    }

    /// Field names are frozen: renaming one breaks every file already written.
    func testFieldNamesNeverChange() throws {
        var nutrients = Nutrients()
        nutrients.caffeineMg = 80
        let drink = BackupFile.Drink(timestamp: now, name: "Coffee", category: "coffee", volumeML: 200, alcoholPercent: 0,
                                     hydrationPercent: 90, powderGrams: 5, nutrientsPer100ml: nutrients, source: "manual",
                                     barcode: "123", healthSyncID: UUID(), healthWrittenAt: now, price: 4.5)
        let preset = BackupFile.Preset(name: "Coffee", category: "coffee", volumeML: 200, alcoholPercent: 0, hydrationPercent: 90,
                                       powderGrams: 5, nutrientsPer100ml: nutrients, sortOrder: 0, barcode: "123",
                                       inQuickLog: true, price: 4.5)
        let goal = BackupFile.Goal(dayKey: "2026-12-15", goalML: 2000, isEstimate: true, weightKg: 70, workoutMinutes: 30,
                                   workoutML: 250, maxTempC: -4, heatML: 0, coldML: 100)
        let file = BackupFile(exportedAt: now, drinks: [drink], presets: [preset], dayGoals: [goal], settings: ["x": .number(1)])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Backup.encode(file)) as? [String: Any])
        func keys(_ list: String) throws -> Set<String> {
            Set(try XCTUnwrap((json[list] as? [[String: Any]])?.first).keys)
        }

        XCTAssertEqual(Set(json.keys), ["version", "exportedAt", "drinks", "presets", "dayGoals", "settings"])
        XCTAssertEqual(try keys("drinks"), ["timestamp", "name", "category", "volumeML", "alcoholPercent", "hydrationPercent",
                                            "powderGrams", "nutrientsPer100ml", "source", "barcode", "healthSyncID",
                                            "healthWrittenAt", "price"])
        XCTAssertEqual(try keys("presets"), ["name", "category", "volumeML", "alcoholPercent", "hydrationPercent", "powderGrams",
                                             "nutrientsPer100ml", "sortOrder", "barcode", "inQuickLog", "price"])
        XCTAssertEqual(try keys("dayGoals"), ["dayKey", "goalML", "isEstimate", "weightKg", "workoutMinutes", "workoutML",
                                              "maxTempC", "heatML", "coldML"])
        XCTAssertEqual(json["settings"] as? [String: [String: [String: Double]]], ["x": ["number": ["_0": 1]]])
        XCTAssertEqual(json["version"] as? Int, 1)
    }

    /// A small file as another app would write it: only the required fields, dates with
    /// fractions of a second and an offset, an extra field, a category and a setting this
    /// app doesn't know, and no dayGoals.
    func testAFileFromAnotherAppImports() throws {
        let json = """
        {
          "version": 1,
          "exportedAt": "2026-12-16T10:00:00.123Z",
          "writtenBy": "SipSensei for Android 1.0",
          "drinks": [
            {"timestamp": "2026-12-16T09:30:00.5+01:00", "name": "Kombucha", "category": "kombucha", "volumeML": 330,
             "nutrientsPer100ml": {"sugarG": 4.2}, "source": "manual"},
            {"timestamp": "2026-12-16T07:00:00Z", "name": "Water", "category": "water", "volumeML": 250,
             "nutrientsPer100ml": {}, "source": "widget"}
          ],
          "presets": [
            {"name": "Water", "category": "water", "volumeML": 250, "nutrientsPer100ml": {}, "sortOrder": 0, "inQuickLog": true}
          ],
          "settings": {"dailyGoalML": {"number": {"_0": 2500}}, "androidOnly": {"bool": {"_0": true}}}
        }
        """
        let file = try Backup.decode(Data(json.utf8), now: now)
        XCTAssertEqual(file.drinks.count, 2)
        XCTAssertEqual(file.drinks[0].timestamp.timeIntervalSince1970,
                       ISO8601DateFormatter().date(from: "2026-12-16T08:30:00Z")!.timeIntervalSince1970 + 0.5, accuracy: 0.001)
        XCTAssertNil(file.dayGoals)

        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "BackupFormatTests"))
        defaults.removePersistentDomain(forName: "BackupFormatTests")
        _ = try Backup.restore(file, into: container.mainContext, defaults: defaults)
        let drinks = try container.mainContext.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        XCTAssertEqual(drinks.map(\.category), [.water, .other])
        XCTAssertEqual(drinks.map(\.source), [.manual, .manual])
        XCTAssertEqual(defaults.double(forKey: SettingsKey.dailyGoalML), 2500)
    }
}
