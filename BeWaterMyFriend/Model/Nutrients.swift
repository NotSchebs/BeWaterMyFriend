import Foundation

/// Nutrient values **per 100 ml**, one optional field per nutrient.
/// `nil` means "unknown", which is different from 0.
/// The set and units follow Apple Health's dietary data types so that Phase 2
/// can write them without conversion. Fluid volume itself lives on the entry.
nonisolated struct Nutrients: Codable, Hashable, Sendable {
    // Energy and macronutrients
    var energyKcal: Double?
    var proteinG: Double?
    var carbohydratesG: Double?
    var sugarG: Double?
    var fiberG: Double?
    var fatTotalG: Double?
    var fatSaturatedG: Double?
    var fatMonounsaturatedG: Double?
    var fatPolyunsaturatedG: Double?
    var cholesterolMg: Double?

    // Minerals
    var sodiumMg: Double?
    var potassiumMg: Double?
    var calciumMg: Double?
    var magnesiumMg: Double?
    var ironMg: Double?
    var zincMg: Double?
    var phosphorusMg: Double?
    var chlorideMg: Double?
    var copperMg: Double?
    var manganeseMg: Double?
    var seleniumMcg: Double?
    var chromiumMcg: Double?
    var molybdenumMcg: Double?
    var iodineMcg: Double?

    // Vitamins
    var vitaminAMcg: Double?
    var vitaminB6Mg: Double?
    var vitaminB12Mcg: Double?
    var vitaminCMg: Double?
    var vitaminDMcg: Double?
    var vitaminEMg: Double?
    var vitaminKMcg: Double?
    var thiaminMg: Double?
    var riboflavinMg: Double?
    var niacinMg: Double?
    var folateMcg: Double?
    var biotinMcg: Double?
    var pantothenicAcidMg: Double?

    // Stimulants
    var caffeineMg: Double?

    init() {}

    subscript(nutrient: Nutrient) -> Double? {
        get { self[keyPath: nutrient.keyPath] }
        set { self[keyPath: nutrient.keyPath] = newValue }
    }

    /// True when no nutrient is known.
    var isEmpty: Bool {
        Nutrient.allCases.allSatisfy { self[$0] == nil }
    }
}

/// Describes each field of `Nutrients` so views and calculations can loop over
/// all nutrients instead of naming 38 fields by hand.
nonisolated enum Nutrient: String, CaseIterable, Identifiable, Sendable {
    case caffeine
    case energy, protein, carbohydrates, sugar, fiber
    case fatTotal, fatSaturated, fatMonounsaturated, fatPolyunsaturated, cholesterol
    case sodium, potassium, calcium, magnesium, iron, zinc, phosphorus, chloride
    case copper, manganese, selenium, chromium, molybdenum, iodine
    case vitaminA, vitaminB6, vitaminB12, vitaminC, vitaminD, vitaminE, vitaminK
    case thiamin, riboflavin, niacin, folate, biotin, pantothenicAcid

    var id: String { rawValue }

    enum Group: String, CaseIterable, Sendable {
        case stimulants = "Caffeine"
        case macros = "Energy & macronutrients"
        case minerals = "Minerals"
        case vitamins = "Vitamins"

        /// Shown in the drink editor (the raw value is the English name).
        var title: String {
            switch self {
            case .stimulants: String(localized: "Caffeine")
            case .macros: String(localized: "Energy & macronutrients")
            case .minerals: String(localized: "Minerals")
            case .vitamins: String(localized: "Vitamins")
            }
        }
    }

    var group: Group {
        switch self {
        case .caffeine: .stimulants
        case .energy, .protein, .carbohydrates, .sugar, .fiber,
             .fatTotal, .fatSaturated, .fatMonounsaturated, .fatPolyunsaturated, .cholesterol: .macros
        case .sodium, .potassium, .calcium, .magnesium, .iron, .zinc, .phosphorus, .chloride,
             .copper, .manganese, .selenium, .chromium, .molybdenum, .iodine: .minerals
        default: .vitamins
        }
    }

    var unit: String {
        switch self {
        case .energy: "kcal"
        case .protein, .carbohydrates, .sugar, .fiber,
             .fatTotal, .fatSaturated, .fatMonounsaturated, .fatPolyunsaturated: "g"
        case .selenium, .chromium, .molybdenum, .iodine,
             .vitaminA, .vitaminB12, .vitaminD, .vitaminK, .folate, .biotin: "µg"
        default: "mg"
        }
    }

    var displayName: String {
        switch self {
        case .caffeine: String(localized: "Caffeine")
        case .energy: String(localized: "Energy")
        case .protein: String(localized: "Protein")
        case .carbohydrates: String(localized: "Carbohydrates")
        case .sugar: String(localized: "Sugar")
        case .fiber: String(localized: "Fibre")
        case .fatTotal: String(localized: "Fat")
        case .fatSaturated: String(localized: "Saturated fat")
        case .fatMonounsaturated: String(localized: "Monounsaturated fat")
        case .fatPolyunsaturated: String(localized: "Polyunsaturated fat")
        case .cholesterol: String(localized: "Cholesterol")
        case .sodium: String(localized: "Sodium")
        case .potassium: String(localized: "Potassium")
        case .calcium: String(localized: "Calcium")
        case .magnesium: String(localized: "Magnesium")
        case .iron: String(localized: "Iron")
        case .zinc: String(localized: "Zinc")
        case .phosphorus: String(localized: "Phosphorus")
        case .chloride: String(localized: "Chloride")
        case .copper: String(localized: "Copper")
        case .manganese: String(localized: "Manganese")
        case .selenium: String(localized: "Selenium")
        case .chromium: String(localized: "Chromium")
        case .molybdenum: String(localized: "Molybdenum")
        case .iodine: String(localized: "Iodine")
        case .vitaminA: String(localized: "Vitamin A")
        case .vitaminB6: String(localized: "Vitamin B6")
        case .vitaminB12: String(localized: "Vitamin B12")
        case .vitaminC: String(localized: "Vitamin C")
        case .vitaminD: String(localized: "Vitamin D")
        case .vitaminE: String(localized: "Vitamin E")
        case .vitaminK: String(localized: "Vitamin K")
        case .thiamin: String(localized: "Thiamin (B1)")
        case .riboflavin: String(localized: "Riboflavin (B2)")
        case .niacin: String(localized: "Niacin (B3)")
        case .folate: String(localized: "Folate")
        case .biotin: String(localized: "Biotin")
        case .pantothenicAcid: String(localized: "Pantothenic acid")
        }
    }

    var keyPath: WritableKeyPath<Nutrients, Double?> {
        switch self {
        case .caffeine: \.caffeineMg
        case .energy: \.energyKcal
        case .protein: \.proteinG
        case .carbohydrates: \.carbohydratesG
        case .sugar: \.sugarG
        case .fiber: \.fiberG
        case .fatTotal: \.fatTotalG
        case .fatSaturated: \.fatSaturatedG
        case .fatMonounsaturated: \.fatMonounsaturatedG
        case .fatPolyunsaturated: \.fatPolyunsaturatedG
        case .cholesterol: \.cholesterolMg
        case .sodium: \.sodiumMg
        case .potassium: \.potassiumMg
        case .calcium: \.calciumMg
        case .magnesium: \.magnesiumMg
        case .iron: \.ironMg
        case .zinc: \.zincMg
        case .phosphorus: \.phosphorusMg
        case .chloride: \.chlorideMg
        case .copper: \.copperMg
        case .manganese: \.manganeseMg
        case .selenium: \.seleniumMcg
        case .chromium: \.chromiumMcg
        case .molybdenum: \.molybdenumMcg
        case .iodine: \.iodineMcg
        case .vitaminA: \.vitaminAMcg
        case .vitaminB6: \.vitaminB6Mg
        case .vitaminB12: \.vitaminB12Mcg
        case .vitaminC: \.vitaminCMg
        case .vitaminD: \.vitaminDMcg
        case .vitaminE: \.vitaminEMg
        case .vitaminK: \.vitaminKMcg
        case .thiamin: \.thiaminMg
        case .riboflavin: \.riboflavinMg
        case .niacin: \.niacinMg
        case .folate: \.folateMcg
        case .biotin: \.biotinMcg
        case .pantothenicAcid: \.pantothenicAcidMg
        }
    }
}
