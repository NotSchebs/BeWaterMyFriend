import Foundation

/// Gentle notes when someone drinks a lot in a short time or far past the goal.
/// General guidance, never an alarm: the body handles about a litre an hour
/// (Houston Methodist 2024; NATA: don't drink more than you sweat).
nonisolated enum HydrationPace {
    /// More than this within `window` triggers the pace note.
    static let fastLimitML = 1000.0
    static let window: TimeInterval = 60 * 60
    /// The day note: this far over the goal, and at least `dayMinimumML` in total.
    static let dayOverGoalML = 1500.0
    static let dayMinimumML = 4000.0

    enum Note: Equatable {
        /// `since` is when the last hour went over 1 l; the note lasts one hour.
        case fast(since: Date, afterWorkout: Bool)
        case wellPastGoal
    }

    /// Times at which the last hour's drinks first went over the limit. After a
    /// trigger the next one can come only an hour later, so the note shows at
    /// most once per hour.
    static func triggers(drinks: [(time: Date, ml: Double)]) -> [Date] {
        let sorted = drinks.filter { $0.ml > 0 }.sorted { $0.time < $1.time }
        var result: [Date] = []
        var start = 0
        var sum = 0.0
        for drink in sorted {
            sum += drink.ml
            // Keep only drinks within the hour before this one (inclusive).
            while drink.time.timeIntervalSince(sorted[start].time) >= window {
                sum -= sorted[start].ml
                start += 1
            }
            if sum > fastLimitML, result.last.map({ drink.time.timeIntervalSince($0) >= window }) ?? true {
                result.append(drink.time)
            }
        }
        return result
    }

    /// The note to show now, if any. `drinks` are today's drinks with the amount
    /// that counts toward the goal; future entries are ignored.
    static func note(drinks: [(time: Date, ml: Double)], todayML: Double, goalML: Double,
                     hadWorkout: Bool, now: Date) -> Note? {
        let past = drinks.filter { $0.time <= now }
        if let last = triggers(drinks: past).last, now.timeIntervalSince(last) < window {
            return .fast(since: last, afterWorkout: hadWorkout)
        }
        if todayML >= dayMinimumML, todayML > goalML + dayOverGoalML {
            return .wellPastGoal
        }
        return nil
    }

    static func text(for note: Note) -> String {
        switch note {
        case .fast(_, let afterWorkout):
            afterWorkout ? CompanionLines.paceNoteAfterWorkout : CompanionLines.paceNote
        case .wellPastGoal:
            CompanionLines.wellPastGoalNote
        }
    }
}
