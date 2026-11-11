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

/// Builds and applies backups.
enum Backup {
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
        SettingsKey.bedtimeMinutes, SettingsKey.currencyCode, SettingsKey.usualWeeklySpend,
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

    static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupFile.self, from: data)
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
        let progressKeys: Set<String> = [SettingsKey.dojoBestGoalDays, SettingsKey.dojoBelt, SettingsKey.prestigeLevel]
        for (key, value) in file.settings where settingKeys.contains(key) && key != SettingsKey.prestigeBaseGoalDays {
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
