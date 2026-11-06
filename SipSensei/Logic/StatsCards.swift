import Foundation

/// The cards on the Stats screen below the summary row (which always stays).
/// Raw values are stored: never rename them.
enum StatsCard: String, CaseIterable, Identifiable {
    case daily, weekly, weekday, drinkTypes, caffeine, alcohol, bestDay

    var id: String { rawValue }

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

    /// Simple start: only Daily amount, By weekday and What you drank.
    static let defaultHidden: Set<StatsCard> = [.weekly, .caffeine, .alcohol, .bestDay]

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
            guard let card = StatsCard(rawValue: String(isHidden ? part.dropFirst() : part)),
                  !order.contains(card) else { continue }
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

    func isVisible(_ card: StatsCard) -> Bool { !hidden.contains(card) }

    mutating func toggle(_ card: StatsCard) {
        if hidden.contains(card) { hidden.remove(card) } else { hidden.insert(card) }
    }

    /// Charts the drop may stand on: only visible ones.
    var dropCharts: Set<StatsCompanion.Chart> { Set(visible.compactMap(\.dropChart)) }
}
