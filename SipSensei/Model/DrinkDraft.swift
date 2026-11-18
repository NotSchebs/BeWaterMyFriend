import Foundation

/// Editable copy of an entry or preset used by the editor screens.
/// Editing a draft instead of the live model means "Cancel" really discards
/// changes, and nothing half-edited is ever saved.
struct DrinkDraft {
    var timestamp: Date = .now
    var name: String = ""
    var category: DrinkCategory = .water
    var volumeML: Double = 250
    var alcoholPercent: Double?
    /// `nil` = automatic.
    var hydrationPercent: Double?
    /// Grams of powder, only used for powder categories.
    var powderGrams: Double?
    var nutrientsPer100ml = Nutrients()
    var source: EntrySource = .manual
    var barcode: String?
    /// What it costs (Premium money tracker); kept as paid when an entry is edited.
    var price: Double?
    /// For scans: what the database said, shown as a hint while reviewing.
    var scanNote: String?
    /// True when the values came from Open Food Facts (the editor credits it with a link).
    var fromOpenFoodFacts = false
    /// An unknown drink: `category` is only a placeholder until the user picks a
    /// type, so nothing silently counts as water.
    var needsType = false

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && volumeML > 0 && !needsType
    }

    init() {}

    init(entry: DrinkEntry) {
        timestamp = entry.timestamp
        name = entry.name
        category = entry.category
        volumeML = entry.volumeML
        alcoholPercent = entry.alcoholPercent
        hydrationPercent = entry.hydrationPercent
        powderGrams = entry.powderGrams
        nutrientsPer100ml = entry.nutrientsPer100ml
        price = entry.price
    }

    /// Pre-filled from a scan, for the user to review before saving.
    init(scanned product: ScannedProduct) {
        name = product.name
        category = product.category
        volumeML = product.suggestedVolumeML
        powderGrams = product.powderGrams
        alcoholPercent = product.alcoholPercent
        nutrientsPer100ml = product.nutrientsPer100ml
        source = .scan
        barcode = product.barcode
        fromOpenFoodFacts = true
        needsType = product.category == .other  // the database didn't say what it is
        var notes = [product.hasNutrients
            ? String(localized: "From Open Food Facts. Check the values, especially caffeine, before saving.")
            : String(localized: "Open Food Facts knows this barcode but has no nutrition data for it. Add values from the label if you like; they'll be remembered for this barcode.")]
        if product.name.isEmpty { notes.append(String(localized: "It has no name there, so please enter one.")) }
        if needsType { notes.append(String(localized: "Please choose the type of drink.")) }
        if let package = product.packageVolumeML, package != product.suggestedVolumeML {
            notes.append(String(localized: "Package: \(Int(package)) ml."))
        }
        if product.nutrientsPer100ml.caffeineMg == nil, product.category.oftenHasCaffeine {
            notes.append(String(localized: "Caffeine isn't listed for this product. If it has caffeine, add it under Caffeine (it's on the label); it will be remembered for this barcode."))
        }
        if product.powderGrams != nil {
            notes.append(String(localized: "Powder: values are per 100 g of powder. Set your scoop size and how much liquid you mixed it with."))
        } else if product.valuesWerePer100g {
            notes.append(String(localized: "Values were given per 100 g and are used as per 100 ml."))
        }
        scanNote = notes.joined(separator: String(localized: " "))
    }

    /// From a saved preset with the same barcode.
    init(scannedPreset preset: DrinkPreset) {
        self.init(preset: preset)
        source = .scan
        scanNote = String(localized: "Your saved version of this product.")
    }

    /// Unknown product: the user enters it; it's remembered for next time.
    /// `offline`: it couldn't be checked, rather than not being in the database.
    init(unknownBarcode barcode: String, offline: Bool = false) {
        name = String(localized: "")
        source = .scan
        self.barcode = barcode
        needsType = true
        scanNote = offline
            ? String(localized: "Couldn't check this barcode online. Enter the drink once and it will be remembered for this barcode.")
            : String(localized: "Not found in Open Food Facts. Enter it once and it will be remembered for this barcode.")
    }

    init(preset: DrinkPreset) {
        name = preset.name
        category = preset.category
        volumeML = preset.volumeML
        alcoholPercent = preset.alcoholPercent
        hydrationPercent = preset.hydrationPercent
        powderGrams = preset.powderGrams
        nutrientsPer100ml = preset.nutrientsPer100ml
        barcode = preset.barcode
        price = preset.price
    }

    /// A cocktail from the picker: its glass and alcohol, and its name if none is
    /// typed yet. The alcohol-free one becomes a soft drink.
    mutating func pick(_ cocktail: Cocktail) {
        if trimmedName.isEmpty { name = cocktail.name }
        volumeML = cocktail.volumeML
        if cocktail.alcoholPercent > 0 {
            alcoholPercent = cocktail.alcoholPercent
        } else {
            category = .softDrink
            alcoholPercent = nil
            hydrationPercent = nil
        }
    }

    var automaticHydrationPercent: Double {
        DrinkMath.defaultHydrationPercent(category: category, alcoholPercent: effectiveAlcoholPercent)
    }

    var effectiveHydrationPercent: Double {
        hydrationPercent ?? automaticHydrationPercent
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    /// Powder only applies to powder categories.
    var effectivePowderGrams: Double? {
        category.isPowderMix ? (powderGrams ?? category.typicalPowderGrams) : nil
    }

    /// What nutrient values are scaled by in the editor.
    var nutrientBase: Double { effectivePowderGrams ?? volumeML }

    /// Alcohol only applies to alcoholic categories.
    private var effectiveAlcoholPercent: Double? {
        category.isAlcoholic ? alcoholPercent : nil
    }

    func apply(to entry: DrinkEntry) {
        entry.timestamp = timestamp
        entry.name = trimmedName
        entry.category = category
        entry.volumeML = volumeML
        entry.alcoholPercent = effectiveAlcoholPercent
        entry.hydrationPercent = hydrationPercent
        entry.powderGrams = effectivePowderGrams
        entry.nutrientsPer100ml = nutrientsPer100ml
        entry.price = price
        entry.modifiedAt = .now  // restarts the Apple Health write delay
    }

    func apply(to preset: DrinkPreset) {
        preset.name = trimmedName
        preset.category = category
        preset.volumeML = volumeML
        preset.alcoholPercent = effectiveAlcoholPercent
        preset.hydrationPercent = hydrationPercent
        preset.powderGrams = effectivePowderGrams
        preset.nutrientsPer100ml = nutrientsPer100ml
        preset.price = price
        if let barcode { preset.barcode = barcode }
    }

    func makeEntry() -> DrinkEntry {
        let entry = DrinkEntry(
            timestamp: timestamp,
            name: trimmedName,
            category: category,
            volumeML: volumeML,
            alcoholPercent: effectiveAlcoholPercent,
            hydrationPercent: hydrationPercent,
            powderGrams: effectivePowderGrams,
            nutrientsPer100ml: nutrientsPer100ml,
            source: source,
            barcode: barcode
        )
        entry.price = price
        return entry
    }

    func makePreset(sortOrder: Int) -> DrinkPreset {
        let preset = DrinkPreset(
            name: trimmedName,
            category: category,
            volumeML: volumeML,
            alcoholPercent: effectiveAlcoholPercent,
            hydrationPercent: hydrationPercent,
            powderGrams: effectivePowderGrams,
            nutrientsPer100ml: nutrientsPer100ml,
            sortOrder: sortOrder,
            barcode: barcode
        )
        preset.price = price
        return preset
    }
}
