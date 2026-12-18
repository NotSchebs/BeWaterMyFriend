import Foundation
import SwiftData

/// A backup file: all drinks, presets, settings and dojo progress, as JSON.
/// Used to move to a new phone or to restore after deleting the app.
nonisolated struct BackupFile: Codable, Sendable {
    static let currentVersion = 1

    struct Drink: Codable, Sendable, Equatable {
        var timestamp: Date
        var name: String
        var category: String
        var volumeML: Double
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsPer100ml: Nutrients
        var source: String
        var barcode: String?
        var healthSyncID: UUID?
        var healthWrittenAt: Date?
        /// nil in backups from before 11 Nov 2026.
        var price: Double?
    }

    struct Preset: Codable, Sendable, Equatable {
        var name: String
        var category: String
        var volumeML: Double
        var alcoholPercent: Double?
        var hydrationPercent: Double?
        var powderGrams: Double?
        var nutrientsPer100ml: Nutrients
        // Old backups also have isFavourite/starNumber (stars before 4 Nov); they're ignored.
        var sortOrder: Int
        var barcode: String?
        var inQuickLog: Bool
        var price: Double?
    }

    struct Goal: Codable, Sendable, Equatable {
        var dayKey: String
        var goalML: Double
        var isEstimate: Bool
        var weightKg: Double?
        var workoutMinutes: Double?
        var workoutML: Double?
        var maxTempC: Double?
        var heatML: Double?
        var coldML: Double?
    }

    var version = currentVersion
    var exportedAt: Date
    var drinks: [Drink]
    var presets: [Preset]
    /// Each day's own goal. nil in backups from before 2 Nov 2026; those days get filled in.
    var dayGoals: [Goal]?
    /// Settings and dojo progress (numbers, booleans and strings only).
    var settings: [String: SettingValue]

    enum SettingValue: Codable, Sendable, Equatable {
        case number(Double), bool(Bool), text(String)
    }
}

/// Why a backup file was refused. Nothing on the phone changes when this is thrown.
nonisolated enum BackupError: Error, Equatable {
    case tooLarge
    /// Made by a newer SipSensei: update the app first.
    case newerVersion
    /// Not a SipSensei backup, or its data is broken. The text says what failed (for tests and logs).
    case invalid(String)
}

/// Builds and applies backups. The file format is described in docs/backup-format.md.
enum Backup {
    /// Far above 10 years of heavy use (a few MB); bigger files aren't read at all.
    static let maxBytes = 50_000_000
    /// Settings that belong in a backup. Internal flags (seeding, repairs,
    /// pending Health deletes, cached calculations) are left out.
    static let settingKeys: [String] = [
        SettingsKey.dailyGoalML, SettingsKey.dayEndMinutes, SettingsKey.selectedPalette, SettingsKey.customPalettes,
        SettingsKey.dojoBestGoalDays, SettingsKey.dojoBelt, SettingsKey.prestigeLevel, SettingsKey.prestigeBaseGoalDays,
        SettingsKey.healthWriteDelay, SettingsKey.appearance,
        SettingsKey.reminderStartMinutes, SettingsKey.reminderEndMinutes, SettingsKey.reminderIntervalMinutes,
        SettingsKey.reminderSkipOnTrack, SettingsKey.reminderSmart,
        SettingsKey.goalMode, SettingsKey.weightFromHealth, SettingsKey.manualWeightKg, SettingsKey.goalMlPerKg,
        SettingsKey.useWorkouts, SettingsKey.workoutMlPerHour, SettingsKey.useWeather,
        SettingsKey.heatThresholdC, SettingsKey.heatExtraML, SettingsKey.heatMaxExtraML,
        SettingsKey.coldThresholdC, SettingsKey.coldExtraML, SettingsKey.temperatureUnit, SettingsKey.volumeUnit, SettingsKey.paceNotes,
        SettingsKey.weekStart, SettingsKey.hapticsEnabled,
        SettingsKey.statsCards, SettingsKey.statsCalendarMonth, SettingsKey.habits, SettingsKey.caffeineSpeed,
        SettingsKey.bedtimeMinutes, SettingsKey.currencyCode, SettingsKey.usualWeeklySpend, SettingsKey.dropCup,
        SettingsKey.dojoBestStreak, SettingsKey.todayBackground, SettingsKey.dropHat, SettingsKey.dropPlate,
        SettingsKey.dropHand, SettingsKey.dropSuit, SettingsKey.challenges, SettingsKey.monthlyBudget, SettingsKey.alcoholWeeklyLimit,
        SettingsKey.reportIncludesAlcohol, SettingsKey.reportIncludesMoney,
    ]

    @MainActor
    static func make(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) throws -> BackupFile {
        let entries = try context.fetch(FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)]))
        let presets = try context.fetch(FetchDescriptor<DrinkPreset>(sortBy: [SortDescriptor(\.sortOrder)]))
        let dayGoals = try context.fetch(FetchDescriptor<DayGoal>(sortBy: [SortDescriptor(\.dayKey)]))
        var settings: [String: BackupFile.SettingValue] = [:]
        for key in settingKeys {
            switch defaults.object(forKey: key) {
            case let b as Bool where CFGetTypeID(b as CFTypeRef) == CFBooleanGetTypeID(): settings[key] = .bool(b)
            case let n as NSNumber: settings[key] = .number(n.doubleValue)
            case let s as String: settings[key] = .text(s)
            default: break
            }
        }
        return BackupFile(
            exportedAt: now,
            drinks: entries.map {
                .init(timestamp: $0.timestamp, name: $0.name, category: $0.categoryRaw, volumeML: $0.volumeML,
                      alcoholPercent: $0.alcoholPercent, hydrationPercent: $0.hydrationPercent, powderGrams: $0.powderGrams,
                      nutrientsPer100ml: $0.nutrientsPer100ml, source: $0.sourceRaw, barcode: $0.barcode,
                      healthSyncID: $0.healthSyncID, healthWrittenAt: $0.healthWrittenAt, price: $0.price)
            },
            presets: presets.map {
                .init(name: $0.name, category: $0.categoryRaw, volumeML: $0.volumeML, alcoholPercent: $0.alcoholPercent,
                      hydrationPercent: $0.hydrationPercent, powderGrams: $0.powderGrams,
                      nutrientsPer100ml: $0.nutrientsPer100ml, sortOrder: $0.sortOrder,
                      barcode: $0.barcode, inQuickLog: $0.isInQuickLog, price: $0.price)
            },
            dayGoals: dayGoals.map {
                .init(dayKey: $0.dayKey, goalML: $0.goalML, isEstimate: $0.isEstimate, weightKg: $0.weightKg,
                      workoutMinutes: $0.workoutMinutes, workoutML: $0.workoutML, maxTempC: $0.maxTempC,
                      heatML: $0.heatML, coldML: $0.coldML)
            },
            settings: settings
        )
    }

    static func encode(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(file)
    }

    /// Reads and checks a backup. Every import goes through here, so a broken,
    /// oversized or newer file is refused before anything is changed.
    static func decode(_ data: Data, now: Date = .now) throws -> BackupFile {
        guard data.count <= maxBytes else { throw BackupError.tooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // The version first: a newer app may have changed the rest of the layout.
        struct VersionOnly: Decodable { var version: Int? }
        guard let version = (try? decoder.decode(VersionOnly.self, from: data))?.version else {
            throw BackupError.invalid("no version")
        }
        guard version <= BackupFile.currentVersion else { throw BackupError.newerVersion }
        guard version >= 1 else { throw BackupError.invalid("version \(version)") }
        let file: BackupFile
        do { file = try decoder.decode(BackupFile.self, from: data) } catch { throw BackupError.invalid("layout: \(error)") }
        try validate(file, now: now)
        return file
    }

    /// Refuses data that can't be real: impossible numbers, dates outside 2000 … now,
    /// unreadable palettes, absurd text. Unusual but possible values (a 5 l bottle) pass.
    static func validate(_ file: BackupFile, now: Date) throws {
        func fail(_ why: String) -> BackupError { .invalid(why) }
        let earliest = Date(timeIntervalSince1970: 946_684_800)  // 1 Jan 2000
        let latest = now.addingTimeInterval(2 * 86_400)          // time zones and clock drift
        func date(_ d: Date?, _ what: String) throws {
            guard let d else { return }
            guard d >= earliest, d <= latest else { throw fail("\(what) date \(d)") }
        }
        func amount(_ v: Double?, _ what: String, max: Double = .greatestFiniteMagnitude) throws {
            guard let v else { return }
            guard v.isFinite, v >= 0, v <= max else { throw fail("\(what) \(v)") }
        }
        func text(_ t: String?, _ what: String) throws {
            guard (t?.count ?? 0) <= 500 else { throw fail("\(what) too long") }
        }
        func nutrients(_ n: Nutrients, _ what: String) throws {
            let values = try JSONDecoder().decode([String: Double].self, from: JSONEncoder().encode(n))
            for (key, v) in values { try amount(v, "\(what) \(key)") }
        }

        guard file.drinks.count <= 1_000_000, file.presets.count <= 10_000, (file.dayGoals?.count ?? 0) <= 100_000
        else { throw fail("too many items") }
        try date(file.exportedAt, "export")
        for d in file.drinks {
            try date(d.timestamp, "drink"); try date(d.healthWrittenAt, "Health")
            try amount(d.volumeML, "amount"); try amount(d.alcoholPercent, "alcohol", max: 100)
            try amount(d.hydrationPercent, "hydration"); try amount(d.powderGrams, "powder"); try amount(d.price, "price")
            try nutrients(d.nutrientsPer100ml, "drink")
            for t in [d.name, d.category, d.source, d.barcode ?? ""] { try text(t, "drink text") }
        }
        for p in file.presets {
            try amount(p.volumeML, "preset amount"); try amount(p.alcoholPercent, "preset alcohol", max: 100)
            try amount(p.hydrationPercent, "preset hydration"); try amount(p.powderGrams, "preset powder")
            try amount(p.price, "preset price"); try nutrients(p.nutrientsPer100ml, "preset")
            for t in [p.name, p.category, p.barcode ?? ""] { try text(t, "preset text") }
        }
        let dayKey = /^\d{4}-\d{2}-\d{2}$/
        for g in file.dayGoals ?? [] {
            guard g.dayKey.wholeMatch(of: dayKey) != nil else { throw fail("day key \(g.dayKey)") }
            for v in [g.goalML, g.weightKg, g.workoutMinutes, g.workoutML, g.heatML, g.coldML] { try amount(v, "goal") }
            if let t = g.maxTempC, !t.isFinite { throw fail("temperature") }
        }
        for (key, value) in file.settings {
            switch value {
            case .number(let n): guard n.isFinite else { throw fail("setting \(key)") }
            case .text(let t):
                guard t.count <= 200_000 else { throw fail("setting \(key) too long") }
                if key == SettingsKey.customPalettes { try palettes(t) }
            case .bool: break
            }
        }
    }

    private static func palettes(_ text: String) throws {
        guard let list = try? JSONDecoder().decode([DrinkPalette].self, from: Data(text.utf8)), list.count <= 200,
              list.allSatisfy({ p in p.name.count <= 500 && p.colors.values.allSatisfy { DrinkPalette.rgb(hex: $0) != nil } })
        else { throw BackupError.invalid("palettes") }
    }

    struct ImportResult: Equatable {
        var addedDrinks = 0
        var skippedDrinks = 0
        var addedPresets = 0
    }

    /// Adds what isn't there yet; existing drinks and presets are kept, so
    /// importing the same file twice changes nothing. Dojo progress only goes up.
    /// Drinks keep their Health state, so drinks already in Apple Health aren't written twice.
    @MainActor
    static func restore(_ file: BackupFile, into context: ModelContext, defaults: UserDefaults = .standard) throws -> ImportResult {
        var result = ImportResult()
        let existing = try context.fetch(FetchDescriptor<DrinkEntry>())
        var keys = Set(existing.map { drinkKey(timestamp: $0.timestamp, name: $0.name, volumeML: $0.volumeML) })
        for d in file.drinks {
            let key = drinkKey(timestamp: d.timestamp, name: d.name, volumeML: d.volumeML)
            guard !keys.contains(key) else { result.skippedDrinks += 1; continue }
            let entry = DrinkEntry(timestamp: d.timestamp, name: d.name,
                                   category: DrinkCategory(rawValue: d.category) ?? .other, volumeML: d.volumeML,
                                   alcoholPercent: d.alcoholPercent, hydrationPercent: d.hydrationPercent,
                                   powderGrams: d.powderGrams, nutrientsPer100ml: d.nutrientsPer100ml,
                                   source: EntrySource(rawValue: d.source) ?? .manual, barcode: d.barcode)
            entry.healthSyncID = d.healthSyncID
            entry.healthWrittenAt = d.healthWrittenAt
            entry.price = d.price
            if let written = d.healthWrittenAt { entry.modifiedAt = written }
            context.insert(entry)
            keys.insert(key)
            result.addedDrinks += 1
        }

        // A day's goal already on this phone stays.
        var goalKeys = Set(try context.fetch(FetchDescriptor<DayGoal>()).map(\.dayKey))
        for g in file.dayGoals ?? [] where goalKeys.insert(g.dayKey).inserted {
            let goal = DayGoal(dayKey: g.dayKey, goalML: g.goalML, isEstimate: g.isEstimate)
            goal.weightKg = g.weightKg
            goal.workoutMinutes = g.workoutMinutes
            goal.workoutML = g.workoutML
            goal.maxTempC = g.maxTempC
            goal.heatML = g.heatML
            goal.coldML = g.coldML
            context.insert(goal)
        }

        var presets = try context.fetch(FetchDescriptor<DrinkPreset>())
        for p in file.presets.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            let category = DrinkCategory(rawValue: p.category) ?? .other
            guard QuickLogRules.existingPreset(barcode: p.barcode, name: p.name, category: category, in: presets) == nil else { continue }
            let preset = DrinkPreset(name: p.name, category: category, volumeML: p.volumeML, alcoholPercent: p.alcoholPercent,
                                     hydrationPercent: p.hydrationPercent, powderGrams: p.powderGrams,
                                     nutrientsPer100ml: p.nutrientsPer100ml,
                                     sortOrder: presets.count, barcode: p.barcode)
            preset.isInQuickLog = p.inQuickLog && !QuickLogRules.isFull(presets)
            preset.price = p.price
            context.insert(preset)
            presets.append(preset)
            result.addedPresets += 1
        }
        // Imported drinks go after the phone's own, so its stars (the top three) stay.
        try context.save()
        // Imported drinks can be older than the archive: count everything again.
        // Older days may also need a goal filled in.
        if result.addedDrinks > 0 {
            defaults.removeObject(forKey: SettingsKey.dojoArchive)
            defaults.removeObject(forKey: SettingsKey.dayGoalsFilledUntil)
        }

        // Prestige base belongs to the prestige level: only take it from a file
        // with a higher prestige, otherwise ranks would be counted from the wrong point.
        func number(_ key: String) -> Double? {
            if case .number(let n) = file.settings[key] { n } else { nil }
        }
        let filePrestige = number(SettingsKey.prestigeLevel) ?? 0
        if filePrestige > defaults.double(forKey: SettingsKey.prestigeLevel) {
            defaults.set(number(SettingsKey.prestigeBaseGoalDays) ?? 0, forKey: SettingsKey.prestigeBaseGoalDays)
        }

        // Settings: take the backup's values; progress counters only ever go up.
        let progressKeys: Set<String> = [SettingsKey.dojoBestGoalDays, SettingsKey.dojoBelt, SettingsKey.prestigeLevel,
                                         SettingsKey.dojoBestStreak]
        for (key, value) in file.settings where settingKeys.contains(key) && key != SettingsKey.prestigeBaseGoalDays {
            // Palettes are merged (16 Dec 2026): ones made after the backup stay, and so does the chosen one.
            if key == SettingsKey.selectedPalette, defaults.string(forKey: key) != nil { continue }
            if key == SettingsKey.customPalettes, case .text(let text) = value {
                let decoded = { (t: String?) in (try? JSONDecoder().decode([DrinkPalette].self, from: Data((t ?? "").utf8))) ?? [] }
                let merged = DrinkPalette.merging(decoded(text), into: decoded(defaults.string(forKey: key)))
                if let data = try? JSONEncoder().encode(merged) { defaults.set(String(decoding: data, as: UTF8.self), forKey: key) }
                continue
            }
            switch value {
            case .number(let n):
                if progressKeys.contains(key) {
                    defaults.set(max(n, defaults.double(forKey: key)), forKey: key)
                } else {
                    defaults.set(n, forKey: key)
                }
            case .bool(let b): defaults.set(b, forKey: key)
            case .text(let s): defaults.set(s, forKey: key)
            }
        }
        return result
    }

    /// Same drink = same second, name and amount.
    static func drinkKey(timestamp: Date, name: String, volumeML: Double) -> String {
        "\(Int(timestamp.timeIntervalSince1970))|\(QuickLogRules.normalized(name))|\(Int(volumeML.rounded()))"
    }

    static func fileName(now: Date = .now) -> String {
        "SipSensei-backup-\(now.formatted(.iso8601.year().month().day()))"
    }
}
