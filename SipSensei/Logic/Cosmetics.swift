import Foundation

/// Block 4 (16 Dec 2026): looks for Today and the drop. Earned ones are free and stay
/// once earned; supporter ones are Premium; the cup comes with the first tip.
/// Everything is switched in Settings › Appearance.

/// The zodiac animals in unlock order. The dragon is last on purpose (user's favourite):
/// it's the 365-day reward, not 5th as in the traditional order.
nonisolated enum ZodiacAnimal: String, CaseIterable, Sendable {
    case rat, ox, tiger, rabbit, snake, horse, goat, monkey, rooster, dog, pig, dragon

    /// Best streak (goal days in a row) that unlocks it.
    var streakDays: Int {
        [3, 7, 14, 21, 30, 45, 60, 90, 120, 180, 270, 365][Self.allCases.firstIndex(of: self)!]
    }

    /// Drawn as a one-colour silhouette of the system emoji (Views/TodayBackground.swift).
    var emoji: String {
        switch self {
        case .rat: "🐀"; case .ox: "🐂"; case .tiger: "🐅"; case .rabbit: "🐇"; case .snake: "🐍"; case .horse: "🐎"
        case .goat: "🐐"; case .monkey: "🐒"; case .rooster: "🐓"; case .dog: "🐕"; case .pig: "🐖"; case .dragon: "🐉"
        }
    }

    /// Hex colour of the animals on the waves.
    var tint: String {
        switch self {
        case .rat: "#7A7F8C"; case .ox: "#8B5E3C"; case .tiger: "#E07A1F"; case .rabbit: "#D9799B"
        case .snake: "#3C9A5F"; case .horse: "#A0522D"; case .goat: "#9C8A5A"; case .monkey: "#B07842"
        case .rooster: "#D2452F"; case .dog: "#C08A4A"; case .pig: "#E58FA0"; case .dragon: "#2F7D6D"
        }
    }
}

/// The pattern behind the ring on Today. Stored as text: "waves", "zodiac.rat", "sakura", "goldenDragon".
nonisolated enum TodayBackground: Hashable, Sendable {
    case waves, zodiac(ZodiacAnimal), sakura, goldenDragon

    init(stored: String) {
        switch stored {
        case "sakura": self = .sakura
        case "goldenDragon": self = .goldenDragon
        default:
            if stored.hasPrefix("zodiac."), let animal = ZodiacAnimal(rawValue: String(stored.dropFirst(7))) {
                self = .zodiac(animal)
            } else {
                self = .waves
            }
        }
    }

    var stored: String {
        switch self {
        case .waves: "waves"
        case .zodiac(let animal): "zodiac.\(animal.rawValue)"
        case .sakura: "sakura"
        case .goldenDragon: "goldenDragon"
        }
    }

    static var all: [TodayBackground] { [.waves] + ZodiacAnimal.allCases.map { .zodiac($0) } + [.sakura, .goldenDragon] }
}

/// What the drop holds in its hand (one at a time).
nonisolated enum HandItem: String, CaseIterable, Sendable {
    case none, cup, orb, stick
}

/// Everything the drop wears. Built from the settings by `Cosmetics.look`, after unlocks.
nonisolated struct DropLook: Equatable, Sendable {
    var hat = false
    var plate = false
    var hand = HandItem.none
    /// The easter egg: yellow suit with black side stripes, and nunchaku.
    var suit = false
}

/// Which looks are earned or bought.
nonisolated struct CosmeticUnlocks: Equatable, Sendable {
    /// Best goal-day streak ever (`SettingsKey.dojoBestStreak`, only goes up).
    var bestStreak = 0
    /// Most goal days ever counted (before any prestige reset).
    var bestGoalDays = 0
    var prestigeLevel = 0
    var premium = false
    var cup = false

    var zodiac: [ZodiacAnimal] { ZodiacAnimal.allCases.filter { bestStreak >= $0.streakDays } }

    /// One app icon per coloured belt reached (white is the normal icon), plus two Dan icons:
    /// `.dan1` stands for 1st–5th Dan, `.dan6` for 6th–10th (18 Dec 2026). Prestige means all were reached.
    var beltIcons: [Belt] {
        let reached = prestigeLevel > 0 ? Belt.dan10 : Belt.belt(forGoalDays: bestGoalDays)
        return Belt.allCases.filter { ($0 > .white && $0 <= .black || $0 == .dan1 || $0 == .dan6) && $0 <= reached }
    }

    /// Hidden until earned: a full year's streak, or prestige (only possible after 10th Dan).
    var easterEgg: Bool { bestStreak >= 365 || prestigeLevel > 0 }

    func allows(_ background: TodayBackground) -> Bool {
        switch background {
        case .waves: true
        case .zodiac(let animal): bestStreak >= animal.streakDays
        case .sakura, .goldenDragon: premium
        }
    }

    func allows(_ hand: HandItem) -> Bool {
        switch hand {
        case .none: true
        case .cup: cup
        case .orb, .stick: premium
        }
    }

    /// The chosen look, keeping only what's unlocked (a lapsed trial hides Premium items; nothing is forgotten).
    func look(hat: Bool, plate: Bool, hand: HandItem, suit: Bool) -> DropLook {
        DropLook(hat: hat && premium, plate: plate && premium,
                 hand: allows(hand) ? hand : .none, suit: suit && easterEgg)
    }
}
