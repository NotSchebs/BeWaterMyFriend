import Foundation
import SwiftData

/// Presets created on first launch. Caffeine and alcohol values are typical
/// estimates, not measurements; the user can edit or delete every preset.
enum DefaultPresets {
    static func make() -> [DrinkPreset] {
        func caffeine(_ mgPer100ml: Double) -> Nutrients {
            var n = Nutrients()
            n.caffeineMg = mgPer100ml
            return n
        }

        return [
            DrinkPreset(name: String(localized: "Glass of water"), category: .water, volumeML: 250, sortOrder: 0),
            DrinkPreset(name: String(localized: "Bottle of water"), category: .water, volumeML: 500, sortOrder: 1),
            // ~63 mg per 30 ml shot
            DrinkPreset(name: "Espresso", category: .coffee, volumeML: 30, nutrientsPer100ml: caffeine(210), sortOrder: 2),
            // ~95 mg per 240 ml cup
            DrinkPreset(name: String(localized: "Coffee"), category: .coffee, volumeML: 250, nutrientsPer100ml: caffeine(40), sortOrder: 3),
            // ~30 mg per 250 ml cup
            DrinkPreset(name: String(localized: "Black tea"), category: .tea, volumeML: 250, nutrientsPer100ml: caffeine(12), sortOrder: 4),
            DrinkPreset(name: String(localized: "Herbal tea"), category: .tea, volumeML: 250, sortOrder: 5),
            DrinkPreset(name: String(localized: "Beer"), category: .beer, volumeML: 330, alcoholPercent: 5, sortOrder: 6),
            DrinkPreset(name: String(localized: "Glass of wine"), category: .wine, volumeML: 150, alcoholPercent: 12, sortOrder: 7),
        ]
    }

    /// Inserts the defaults on first launch only, so presets the user deleted
    /// don't come back.
    static func seedIfNeeded(in context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: SettingsKey.didSeedPresets) else { return }
        let count = (try? context.fetchCount(FetchDescriptor<DrinkPreset>())) ?? 0
        if count == 0 {
            make().forEach { context.insert($0) }
            try? context.save()
        }
        defaults.set(true, forKey: SettingsKey.didSeedPresets)
    }
}
