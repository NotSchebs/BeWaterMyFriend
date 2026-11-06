import Foundation
import SwiftData

/// Settings › Data & Health › Delete all data (6 Nov 2026). Removes every drink,
/// preset and day goal, every setting (goal, belts and progress, palettes,
/// reminders, backups' folder) and the widgets' copy, then starts again like a
/// new install: default presets and the tutorial come back.
///
/// Drinks already written to Apple Health stay there: the app deletes the
/// database directly, not through `EntryActions.delete`, so nothing is sent to
/// Health. Backup files the user saved stay where they are, too.
@MainActor
enum DataWipe {
    /// `domain` is the settings' name: the bundle ID for `.standard`, the suite name otherwise.
    static func deleteAll(context: ModelContext, defaults: UserDefaults, domain: String,
                          widgetStore: UserDefaults? = WidgetStore.shared) throws {
        try context.delete(model: DrinkEntry.self)
        try context.delete(model: DrinkPreset.self)
        try context.delete(model: DayGoal.self)
        try context.save()

        defaults.removePersistentDomain(forName: domain)
        if let widgetStore { WidgetStore.clear(in: widgetStore) }

        // A fresh start, as on the very first launch.
        FirstLaunch.prepare(defaults: defaults)
        DefaultPresets.seedIfNeeded(in: context, defaults: defaults)
    }
}
