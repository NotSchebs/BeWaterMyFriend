import Foundation

/// The ninja drop's wording. Most messages have a few variants so the drop
/// doesn't say the same sentence every time; `seed` picks one. Callers pass a
/// seed that stays the same while the screen is open (e.g. the day number) and
/// changes with a tap, so the text never flickers on its own.
/// Variant 0 is always the plain one (used in tests).
enum CompanionLines {
    static func pick(_ variants: [String], seed: Int) -> String {
        let n = variants.count
        return variants[((seed % n) + n) % n]
    }

    /// A seed that changes once per day.
    static func daySeed(_ date: Date, calendar: Calendar) -> Int {
        calendar.ordinality(of: .day, in: .era, for: date) ?? 0
    }

    // MARK: Today

    /// What the drop says on the Today screen and the Large widget.
    static func todayMessage(mood: CompanionMood, progress: Double) -> String {
        switch mood {
        case .drunk: return String(localized: "Whoa… the room is spinning. Water break?")
        case .tipsy: return String(localized: "Feeling a bit wobbly… hic!")
        case .hyper: return String(localized: "Caffeine rush! Zoom zoom!")
        case .strong: return String(localized: "Protein power! Feeling strong.")
        case .charged: return String(localized: "Fully charged with electrolytes!")
        case .calm: break
        }
        switch progress {
        case ..<0.01: return String(localized: "Your training begins. One sip at a time.")
        case ..<0.5: return String(localized: "Flow like water.")
        case ..<1: return String(localized: "More than halfway. Keep flowing.")
        default: return String(localized: "Goal reached. Well trained!")
        }
    }

    // MARK: Day replay

    static func replayStart(seed: Int) -> String {
        pick([String(localized: "Back to the start of the day…"), String(localized: "Rewinding… empty again!"), String(localized: "Let's see how today went.")], seed: seed)
    }

    /// One line per drink while replaying, e.g. String(localized: "Coffee – now I'm hyper!").
    static func replayLine(name: String, mood: CompanionMood, moodChanged: Bool) -> String {
        guard moodChanged else { return name }
        switch mood {
        case .calm: return String(localized: "\(name) – calm again.")
        case .hyper: return String(localized: "\(name) – now I'm hyper!")
        case .tipsy: return String(localized: "\(name) – getting tipsy…")
        case .drunk: return String(localized: "\(name) – whoa, drunk!")
        case .strong: return String(localized: "\(name) – feeling strong!")
        case .charged: return String(localized: "\(name) – charged up!")
        }
    }

    // MARK: History

    static func bestDay(ml: Double, dayText: String, monthText: String, seed: Int) -> String {
        let amount = Format.volume(ml)
        return pick([String(localized: "Best day of the month: \(amount) on \(dayText)."),
                     String(localized: "My favourite day in \(monthText): \(amount)!"),
                     String(localized: "\(amount) on \(dayText). The best one this month.")], seed: seed)
    }

    // MARK: Stats taps

    static func statsDay(ml: Double?, goalML: Double, dayText: String, seed: Int) -> String {
        guard let ml else {
            return pick([String(localized: "Nothing logged on \(dayText)."),
                         String(localized: "No data for \(dayText). Was I forgotten?"),
                         String(localized: "\(dayText) is a blank page."),
                         String(localized: "\(dayText): no entries, no verdict.")], seed: seed)
        }
        let amount = Format.volume(ml)
        if goalML > 0 && ml >= goalML {
            return pick([String(localized: "\(dayText): \(amount). Goal reached!"),
                         String(localized: "\(dayText): \(amount). Well trained!"),
                         String(localized: "\(dayText): \(amount). That's how a ninja trains."),
                         String(localized: "\(dayText): \(amount). Flowing like a river that day.")], seed: seed)
        }
        let missing = Format.volume(max(goalML - ml, 0))
        return pick([String(localized: "\(dayText): \(amount), \(missing) short."),
                     String(localized: "\(dayText): \(amount). \(missing) to go that day."),
                     String(localized: "\(dayText): \(amount). Every sip counts, \(missing) more next time."),
                     String(localized: "\(dayText): \(amount). A good session, the goal was \(missing) away.")], seed: seed)
    }

    static func statsCaffeine(mg: Double, dayText: String, seed: Int) -> String {
        guard mg > 0 else {
            return pick([String(localized: "No caffeine on \(dayText)."),
                         String(localized: "\(dayText): no caffeine. A calm day."),
                         String(localized: "\(dayText): no caffeine. Still as a pond."),
                         String(localized: "\(dayText): zero buzz, full zen.")], seed: seed)
        }
        let amount = Format.mg(mg)
        return pick([String(localized: "\(dayText): \(amount) caffeine."),
                     String(localized: "\(dayText): \(amount) caffeine. Buzz!"),
                     String(localized: "\(dayText): \(amount) caffeine. Zoom zoom!"),
                     String(localized: "\(dayText): \(amount) caffeine. My headband was vibrating.")], seed: seed)
    }

    static func statsAlcohol(standardDrinks: Double, dayText: String, seed: Int) -> String {
        guard standardDrinks > 0 else {
            return pick([String(localized: "No alcohol on \(dayText)."),
                         String(localized: "\(dayText): no alcohol. Clear head!"),
                         String(localized: "\(dayText): no alcohol. Sharp as a blade."),
                         String(localized: "\(dayText): alcohol-free and steady on my feet.")], seed: seed)
        }
        let amount = Format.standardDrinks(standardDrinks)
        return pick([String(localized: "\(dayText): \(amount) std. drinks."),
                     String(localized: "\(dayText): \(amount) std. drinks. Cheers!"),
                     String(localized: "\(dayText): \(amount) std. drinks. Even ninjas need a day off."),
                     String(localized: "\(dayText): \(amount) std. drinks. A glass of water for the road?")], seed: seed)
    }

    /// `weekText` is the week's first day ("2 Nov").
    static func statsWeek(ml: Double, goalDays: Int, loggedDays: Int, weekText: String, seed: Int) -> String {
        let amount = Format.volume(ml)
        return pick([String(localized: "Week of \(weekText): \(amount) a day. Goal reached \(goalDays)/\(loggedDays)."),
                     String(localized: "Week of \(weekText): \(amount) on average, \(goalDays)/\(loggedDays) goal days."),
                     String(localized: "Week of \(weekText): \(amount) a day. Steady training.")], seed: seed)
    }

    /// `weekdayText` is the full name (String(localized: "Saturday")).
    static func statsWeekday(ml: Double, weekdayText: String, seed: Int) -> String {
        let amount = Format.volume(ml)
        return pick([String(localized: "\(weekdayText)s: \(amount) on average."),
                     String(localized: "A usual \(weekdayText): \(amount)."),
                     String(localized: "\(weekdayText)s average out at \(amount). Nice rhythm."),
                     String(localized: "\(amount) is your \(weekdayText) routine.")], seed: seed)
    }

    // MARK: Add drink

    static func addIdle(seed: Int) -> String {
        pick([String(localized: "What are we drinking?"), String(localized: "Thirsty? Search, scan or make a new one.")], seed: seed)
    }

    static func addSuggestion(name: String, ml: Double, seed: Int) -> String {
        pick([String(localized: "Around this time you usually have \(name) (\(Format.volume(ml))). Tap me to log it."),
              String(localized: "It's \(name) time, isn't it? Tap me and it's ready.")], seed: seed)
    }

    static func addSearching(_ query: String) -> String { String(localized: "Looking for \"\(query)\"…") }

    static func addNotFound(_ query: String) -> String {
        String(localized: "Never had \"\(query)\" before. Scan it or make a new drink?")
    }

    // MARK: Stats donut

    static func statsDrinkType(name: String, ml: Double, share: Double, seed: Int) -> String {
        let percent = Format.percent(share)
        let amount = Format.volume(ml)
        return pick([String(localized: "\(name): \(amount), \(percent) of what you drank."),
                     String(localized: "\(name): \(percent) of the donut. That's \(amount)."),
                     String(localized: "\(name) has a \(percent) slice: \(amount) in total."),
                     String(localized: "\(percent) of your drinks: \(name). Good to know!")], seed: seed)
    }

    // MARK: Drinking pace (HydrationPace)

    nonisolated static let paceNote = String(localized: "That's a lot in a short time. Your body handles about a litre an hour, so steady sips work better than big gulps.")
    nonisolated static let paceNoteAfterWorkout = String(localized: "That's a lot in a short time. After a long workout, a drink with a little salt helps more than plain water.")
    nonisolated static let wellPastGoalNote = String(localized: "You're well past today's goal, no need to keep going unless you're thirsty.")

    // MARK: Black belt

    /// In martial arts the black belt is the beginning, so the screen says so and
    /// then shows a line about water from the Tao Te Ching (chapter 8).
    static let blackBeltLine = String(localized: "Black belt is just the beginning")

    /// One line from Stephen Mitchell's translation (1988), quoted with attribution.
    /// Don't add the sentences that follow it in that translation.
    static let laoTzuQuote = String(localized: "The supreme good is like water, which nourishes all things without trying to.")
}
