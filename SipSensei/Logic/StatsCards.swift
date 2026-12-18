import Foundation

/// The cards on the Stats screen below the summary row (which always stays).
/// Raw values are stored: never rename them.
enum StatsCard: String, CaseIterable, Identifiable {
    // The overhaul (11 Nov 2026): 12 cards, at most 15. Kept raw values got new
    // titles: timeOfDay = Routine, caffeineLeft = Caffeine today, workouts = Training & weather.
    case daily, weekday, drinkTypes, caffeine, alcohol, habits, timeOfDay, caffeineLeft, workouts
    // Free, 18 Dec 2026. Existing users get it at the end of their order, hidden.
    case challenges
    // Premium: marked with a lock, unlocked through `PremiumAccess`. Training & weather is free (16 Dec 2026).
    case compare, money, sleep

    var id: String { rawValue }

    var isPremium: Bool {
        switch self {
        case .compare, .money, .sleep: true
        default: false
        }
    }

    /// Cards merged into another one on 11 Nov 2026 (old raw value → new home).
    /// Removed cards (streak, bestDay, belt, calendar, year, weekly) aren't listed: they're dropped.
    static let mergedInto: [String: StatsCard] = [
        "firstLast": .timeOfDay, "pace": .timeOfDay, "alcoholFree": .alcohol, "lastCaffeine": .caffeine,
        "waterShare": .drinkTypes, "drinkCount": .drinkTypes, "weekend": .weekday,
        "custom": .compare, "nutrients": .compare, "temperature": .workouts, "goalChanges": .workouts,
    ]

    /// The drop's chart for this card, if it can stand on it.
    var dropChart: StatsCompanion.Chart? {
        switch self {
        case .daily: .daily
        case .weekday: .weekday
        case .caffeine: .caffeine
        case .alcohol: .alcohol
        default: nil
        }
    }
}

/// Which Stats cards show, and in what order. Stored as one line of text,
/// e.g. "daily,weekday,drinkTypes,-weekly,-caffeine" ("-" = hidden), so a
/// later Customise screen can reorder without a new setting.
struct StatsLayout: Equatable {
    private(set) var order: [StatsCard]
    private(set) var hidden: Set<StatsCard>

    /// New users start with Daily amount, What you drank, Caffeine, Habits and Challenge (since 1.1).
    /// Existing users find Challenge in the Add tray (cards missing from the stored text are added hidden).
    static let defaultHidden = Set(StatsCard.allCases).subtracting([.daily, .drinkTypes, .caffeine, .habits, .challenges])

    /// Reads the stored text. Empty → the default. Unknown keys (from another
    /// version) are dropped; cards missing from the text are added hidden.
    init(stored: String) {
        guard !stored.isEmpty else {
            order = StatsCard.allCases
            hidden = Self.defaultHidden
            return
        }
        var order: [StatsCard] = []
        var hidden: Set<StatsCard> = []
        for part in stored.split(separator: ",") {
            let isHidden = part.hasPrefix("-")
            let key = String(isHidden ? part.dropFirst() : part)
            guard let card = StatsCard(rawValue: key) ?? StatsCard.mergedInto[key] else { continue }
            if order.contains(card) {
                // A merged card: any shown old card shows its new home.
                if !isHidden && StatsCard(rawValue: key) == nil { hidden.remove(card) }
                continue
            }
            order.append(card)
            if isHidden { hidden.insert(card) }
        }
        for card in StatsCard.allCases where !order.contains(card) {
            order.append(card)
            hidden.insert(card)
        }
        self.order = order
        self.hidden = hidden
    }

    var stored: String {
        order.map { hidden.contains($0) ? "-\($0.rawValue)" : $0.rawValue }.joined(separator: ",")
    }

    var visible: [StatsCard] { order.filter { !hidden.contains($0) } }

    mutating func toggle(_ card: StatsCard) {
        if hidden.contains(card) { show(card) } else { hide(card) }
    }

    mutating func hide(_ card: StatsCard) { hidden.insert(card) }

    /// Shows a hidden card at the end of the shown ones.
    mutating func show(_ card: StatsCard) {
        guard hidden.contains(card) else { return }
        hidden.remove(card)
        order.removeAll { $0 == card }
        order.insert(card, at: order.lastIndex { !hidden.contains($0) }.map { $0 + 1 } ?? 0)
    }

    /// Reorders the shown cards (offsets as in `visible`); hidden ones keep their place after them.
    mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var shown = visible
        let moving = source.sorted().map { shown[$0] }
        for index in source.sorted(by: >) { shown.remove(at: index) }
        let target = destination - source.filter { $0 < destination }.count
        shown.insert(contentsOf: moving, at: min(max(target, 0), shown.count))
        order = shown + order.filter { hidden.contains($0) }
    }

    /// For the Add tray: the hidden cards, in their stored order.
    var addable: [StatsCard] { order.filter { hidden.contains($0) } }

    /// Charts the drop may stand on: only visible ones.
}
