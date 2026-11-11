import Foundation

/// Fixed list of drink types. Used for grouping in dashboards and for deciding
/// what counts toward the daily water goal. The free-text `name` on an entry
/// is what the user sees ("Rivella Rot"); the category is what the app groups by.
nonisolated enum DrinkCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case water
    case sparklingWater
    case tea
    case coffee
    case juice
    case softDrink
    case energyDrink
    case milk
    /// Ready-to-drink electrolytes or sports drink.
    case sportsDrink
    /// Powder or a tablet mixed into water (weighed in grams, like a scoop).
    case electrolytes
    /// Powder mixed into water or milk.
    case proteinShake
    /// Ready-to-drink protein shake (no powder to measure).
    case proteinDrink
    case beer
    case wine
    case spirits
    case cocktail
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .water: String(localized: "Water")
        case .sparklingWater: String(localized: "Sparkling water")
        case .tea: String(localized: "Tea")
        case .coffee: String(localized: "Coffee")
        case .juice: String(localized: "Juice")
        case .softDrink: String(localized: "Soft drink")
        case .energyDrink: String(localized: "Energy drink")
        case .milk: String(localized: "Milk")
        case .sportsDrink: String(localized: "Electrolyte / sports drink")
        case .electrolytes: String(localized: "Electrolyte powder / tablet")
        case .proteinShake: String(localized: "Protein shake (powder)")
        case .proteinDrink: String(localized: "Protein drink")
        case .beer: String(localized: "Beer")
        case .wine: String(localized: "Wine")
        case .spirits: String(localized: "Spirits")
        case .cocktail: String(localized: "Cocktail")
        case .other: String(localized: "Other")
        }
    }

    var symbolName: String {
        switch self {
        case .water, .sparklingWater: "drop.fill"
        case .tea: "leaf.fill"
        case .coffee: "cup.and.saucer.fill"
        case .juice: "carrot.fill"
        case .softDrink, .energyDrink, .sportsDrink: "takeoutbag.and.cup.and.straw.fill"
        case .milk: "waterbottle.fill"
        case .electrolytes: "bolt.fill"
        case .proteinShake, .proteinDrink: "dumbbell.fill"
        case .beer: "mug.fill"
        case .wine, .cocktail: "wineglass.fill"
        case .spirits: "flame.fill"
        case .other: "circle.dotted"
        }
    }

    /// Drinks where a missing caffeine value is worth pointing out after a scan.
    var oftenHasCaffeine: Bool {
        [.coffee, .tea, .softDrink, .energyDrink].contains(self)
    }

    /// Made from a scoop of powder: nutrients are per 100 g of powder.
    var isPowderMix: Bool {
        self == .electrolytes || self == .proteinShake
    }

    /// Typical scoop and liquid, used as defaults.
    var typicalPowderGrams: Double { self == .proteinShake ? 30 : 8 }
    var typicalLiquidML: Double { self == .proteinShake ? 300 : 500 }

    /// Types that usually contain caffeine: the editor asks for it right
    /// under the amount. Others still have it among the nutrients.
    var usuallyHasCaffeine: Bool {
        switch self {
        case .coffee, .tea, .energyDrink, .softDrink: true
        default: false
        }
    }

    var isAlcoholic: Bool {
        switch self {
        case .beer, .wine, .spirits, .cocktail: true
        default: false
        }
    }
}

/// Where a logged entry came from. Every drink ends up as a normal entry.
nonisolated enum EntrySource: String, Codable, Sendable {
    case manual
    case preset
    case scan
}
