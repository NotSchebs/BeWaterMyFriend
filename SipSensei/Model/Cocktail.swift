import Foundation

/// A typical glass of a classic cocktail, for the editor's cocktail picker.
/// Estimates agreed 18 Nov: alcohol from the IBA recipe (Difford's Guide where
/// there's none), spirits at 40 %, glass size including mixer and ice melt.
nonisolated struct Cocktail: Hashable, Sendable {
    var name: String
    var volumeML: Double
    var alcoholPercent: Double

    static let all = named + [general, mocktail]

    static let named: [Cocktail] = [
        .init(name: "Long Island Iced Tea", volumeML: 230, alcoholPercent: 13),
        .init(name: "Whiskey Sour", volumeML: 120, alcoholPercent: 15),
        .init(name: "Mojito", volumeML: 180, alcoholPercent: 10),
        .init(name: "Margarita", volumeML: 110, alcoholPercent: 23.5),
        .init(name: "Aperol Spritz", volumeML: 200, alcoholPercent: 8),
        .init(name: "Gin Tonic", volumeML: 190, alcoholPercent: 10.5),
        .init(name: "Negroni", volumeML: 120, alcoholPercent: 20),
        .init(name: "Moscow Mule", volumeML: 200, alcoholPercent: 9),
        .init(name: "Piña Colada", volumeML: 190, alcoholPercent: 10.5),
        .init(name: "Caipirinha", volumeML: 130, alcoholPercent: 18.5),
        .init(name: "Cosmopolitan", volumeML: 120, alcoholPercent: 18.5),
        .init(name: "Espresso Martini", volumeML: 140, alcoholPercent: 18.5),
        .init(name: "Daiquiri", volumeML: 110, alcoholPercent: 22),
        .init(name: "Old Fashioned", volumeML: 80, alcoholPercent: 22.5),
        .init(name: "Dry Martini", volumeML: 90, alcoholPercent: 28.5),
        .init(name: "Mai Tai", volumeML: 160, alcoholPercent: 18),
        .init(name: "Tequila Sunrise", volumeML: 170, alcoholPercent: 10.5),
        .init(name: "Bloody Mary", volumeML: 170, alcoholPercent: 10.5),
        .init(name: "Cuba Libre", volumeML: 200, alcoholPercent: 10),
        .init(name: "White Russian", volumeML: 140, alcoholPercent: 21.5),
        .init(name: "Sex on the Beach", volumeML: 160, alcoholPercent: 12.5),
        .init(name: "Hugo", volumeML: 180, alcoholPercent: 8),
        .init(name: "Paloma", volumeML: 180, alcoholPercent: 11),
        .init(name: "French 75", volumeML: 130, alcoholPercent: 15),
        .init(name: "Pornstar Martini", volumeML: 200, alcoholPercent: 14.5),
    ]

    /// For cocktails not on the list.
    static let general = Cocktail(name: String(localized: "Cocktail (general)"), volumeML: 200, alcoholPercent: 10)
    /// 0 %: picking it turns the drink into a soft drink.
    static let mocktail = Cocktail(name: String(localized: "Mocktail (alcohol-free)"), volumeML: 250, alcoholPercent: 0)
}
