import SwiftData
import XCTest
@testable import SipSensei

/// Automatic backups to a folder the user picked (approved 4 Nov, plan from 2 Nov).
@MainActor
final class AutoBackupTests: XCTestCase {
    private var folder: URL!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: DrinkEntry.self, DrinkPreset.self, DayGoal.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.insert(DrinkEntry(timestamp: date(2026, 11, 4, 9), name: "Water", category: .water, volumeML: 500))
        try context.save()
        return context
    }

    private func files() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    // MARK: When

    func testDueAfterSevenDays() {
        let now = date(2026, 11, 4, 12)
        XCTAssertTrue(AutoBackup.isDue(lastSuccess: nil, now: now), "never backed up")
        XCTAssertFalse(AutoBackup.isDue(lastSuccess: now.addingTimeInterval(-6 * 86400), now: now))
        XCTAssertTrue(AutoBackup.isDue(lastSuccess: now.addingTimeInterval(-7 * 86400), now: now))
        XCTAssertTrue(AutoBackup.isDue(lastSuccess: now.addingTimeInterval(86400), now: now),
                      "a date in the future (clock changed) shouldn't block backups forever")
    }

    // MARK: Names and pruning

    func testFileNameSortsByTime() {
        let a = AutoBackup.fileName(now: date(2026, 11, 4, 9, 5), calendar: zurich)
        let b = AutoBackup.fileName(now: date(2026, 11, 11, 18, 30), calendar: zurich)
        XCTAssertEqual(a, "SipSensei-auto-2026-11-04-0905.json")
        XCTAssertLessThan(a, b)
    }

    func testKeepsTheNewestThreeAndNeverTouchesOtherFiles() {
        let names = ["SipSensei-auto-2026-10-14-0900.json", "SipSensei-auto-2026-10-21-0900.json",
                     "SipSensei-auto-2026-10-28-0900.json", "SipSensei-auto-2026-11-04-0900.json",
                     "SipSensei-backup-2026-10-01.json", "BeWaterMyFriend-backup-2026-09-01.json", "notes.txt"]
        XCTAssertEqual(AutoBackup.filesToDelete(names: names.shuffled()), ["SipSensei-auto-2026-10-14-0900.json"])
        XCTAssertEqual(AutoBackup.filesToDelete(names: Array(names.prefix(3))), [])
        // Files from before the capital S still belong to the automatic backups.
        let mixed = ["Sipsensei-auto-2026-10-28-0900.json", "SipSensei-auto-2026-11-04-0900.json",
                     "SipSensei-auto-2026-11-11-0900.json", "SipSensei-auto-2026-11-18-0900.json"]
        XCTAssertEqual(AutoBackup.filesToDelete(names: mixed), ["Sipsensei-auto-2026-10-28-0900.json"])
    }

    // MARK: Folder kind (for the "On My iPhone" hint)

    func testFolderKind() {
        XCTAssertEqual(AutoBackup.FolderKind.of(path: "/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Backups",
                                                appDocumentsPath: "/var/mobile/Containers/Data/Application/X/Documents"), .iCloud)
        XCTAssertEqual(AutoBackup.FolderKind.of(path: "/private/var/mobile/Containers/Data/Application/X/Documents/Backups",
                                                appDocumentsPath: "/var/mobile/Containers/Data/Application/X/Documents"), .thisApp)
        XCTAssertEqual(AutoBackup.FolderKind.of(path: "/private/var/mobile/Containers/Shared/AppGroup/Y/File Provider Storage/Drive",
                                                appDocumentsPath: "/var/mobile/Containers/Data/Application/X/Documents"), .other)
    }

    // MARK: Writing

    func testWritesARestorableBackupAndPrunes() throws {
        let context = try makeContext()
        for day in [7, 14, 21] {
            let old = AutoBackup.fileName(now: date(2026, 10, day, 9), calendar: zurich)
            try Data("{}".utf8).write(to: folder.appendingPathComponent(old))
        }
        let manual = folder.appendingPathComponent("SipSensei-backup-2026-10-01.json")
        try Data("{}".utf8).write(to: manual)

        let name = try AutoBackup.write(context: context, defaults: defaults, to: folder,
                                        now: date(2026, 11, 4, 12), calendar: zurich)

        XCTAssertEqual(try files(), ["SipSensei-auto-2026-10-14-0900.json", "SipSensei-auto-2026-10-21-0900.json",
                                     "SipSensei-auto-2026-11-04-1200.json", "SipSensei-backup-2026-10-01.json"])
        let file = try Backup.decode(Data(contentsOf: folder.appendingPathComponent(name)))
        XCTAssertEqual(file.drinks.map(\.name), ["Water"])
    }

    func testRunRecordsSuccessAndSkipsWhenNotDue() throws {
        let context = try makeContext()
        defaults.set(true, forKey: SettingsKey.autoBackupEnabled)
        defaults.set(try AutoBackup.bookmark(for: folder), forKey: SettingsKey.autoBackupBookmark)
        let now = date(2026, 11, 4, 12)

        XCTAssertEqual(AutoBackup.runIfDue(context: context, defaults: defaults, now: now), .done)
        XCTAssertEqual(AutoBackup.lastSuccess(defaults), now)
        XCTAssertNil(defaults.string(forKey: SettingsKey.autoBackupError))
        XCTAssertEqual(AutoBackup.runIfDue(context: context, defaults: defaults, now: now.addingTimeInterval(3600)), .notDue)
        XCTAssertEqual(try files().count, 1)
    }

    func testOffOrNoFolderDoesNothing() throws {
        let context = try makeContext()
        XCTAssertEqual(AutoBackup.runIfDue(context: context, defaults: defaults, now: .now), .off)
        defaults.set(true, forKey: SettingsKey.autoBackupEnabled)
        XCTAssertEqual(AutoBackup.runIfDue(context: context, defaults: defaults, now: .now), .noFolder)
    }

    func testAFolderThatIsGoneShowsAnError() throws {
        let context = try makeContext()
        defaults.set(true, forKey: SettingsKey.autoBackupEnabled)
        defaults.set(try AutoBackup.bookmark(for: folder), forKey: SettingsKey.autoBackupBookmark)
        try FileManager.default.removeItem(at: folder)

        XCTAssertEqual(AutoBackup.runIfDue(context: context, defaults: defaults, now: .now), .failed)
        XCTAssertNotNil(defaults.string(forKey: SettingsKey.autoBackupError), "a failed backup must say so")
        XCTAssertNil(AutoBackup.lastSuccess(defaults))
    }

    func testAutoBackupSettingsStayOnThisPhone() {
        for key in [SettingsKey.autoBackupEnabled, SettingsKey.autoBackupBookmark, SettingsKey.autoBackupLastSuccess,
                    SettingsKey.autoBackupError, SettingsKey.autoBackupFolderName] {
            XCTAssertFalse(Backup.settingKeys.contains(key), "\(key) only makes sense on this phone")
        }
        XCTAssertFalse(Backup.settingKeys.contains(SettingsKey.useHealthSleep), "Health permission belongs to the phone")
    }

    /// The Stats overhaul's settings (11 Nov 2026) move with the backup.
    func testStatsSettingsAreBackedUp() {
        for key in [SettingsKey.statsCards, SettingsKey.statsCalendarMonth, SettingsKey.habits, SettingsKey.caffeineSpeed,
                    SettingsKey.bedtimeMinutes, SettingsKey.currencyCode, SettingsKey.usualWeeklySpend] {
            XCTAssertTrue(Backup.settingKeys.contains(key), key)
        }
    }
}
