import Foundation

/// The Alcohol page (18 Dec 2026, step 4 batch 4). Neutral numbers, never a judgement.
/// Free: the weekly limit you set and the current alcohol-free streak. Premium: the longest
/// streak, alcohol-free days per week, the cost per month, when you drink.
/// Only logged days count: a day without any drinks is "no data", never alcohol-free.
@MainActor
enum AlcoholInsights {
    /// Standard drinks per logged day (0 on a logged day without alcohol).
    static func dayTotals(entries: [DrinkEntry], boundary: DayBoundary) -> [Date: Double] {
        var totals: [Date: Double] = [:]
        for entry in entries {
            totals[boundary.logicalDay(for: entry.timestamp), default: 0] += DrinkMath.standardDrinks(alcoholGrams: entry.alcoholGrams)
        }
        return totals
    }

    /// Logged days in a row without alcohol up to the latest logged day, and the longest such run.
    static func streaks(_ totals: [Date: Double]) -> (current: Int, longest: Int) {
        var run = 0, longest = 0
        for day in totals.keys.sorted() {
            run = (totals[day] ?? 0) > 0 ? 0 : run + 1
            longest = max(longest, run)
        }
        return (run, longest)
    }

    /// Standard drinks in the calendar week holding `today` (the user's start of week).
    static func thisWeek(_ totals: [Date: Double], today: Date, calendar: Calendar) -> Double {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: today) else { return 0 }
        return totals.filter { week.contains($0.key) }.values.reduce(0, +)
    }

    struct WeekFree: Equatable, Sendable {
        var weekStart: Date
        var free: Int
        var logged: Int
    }

    /// The last `weeks` calendar weeks, oldest first.
    static func freeDaysPerWeek(_ totals: [Date: Double], today: Date, calendar: Calendar, weeks: Int = 12) -> [WeekFree] {
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        return (0..<weeks).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -back, to: thisWeek),
                  let end = calendar.date(byAdding: .weekOfYear, value: 1, to: start) else { return nil }
            let days = totals.filter { $0.key >= start && $0.key < end }
            return WeekFree(weekStart: start, free: days.values.filter { $0 == 0 }.count, logged: days.count)
        }
    }

    /// Spent on drinks with alcohol per month, the last 12 months, oldest first.
    static func costPerMonth(entries: [DrinkEntry], today: Date, boundary: DayBoundary) -> [(month: Date, total: Double)] {
        let calendar = boundary.calendar
        let thisMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        var byMonth: [Date: Double] = [:]
        for entry in entries where entry.alcoholGrams > 0 {
            guard let price = entry.price, let month = calendar.dateInterval(of: .month, for: boundary.logicalDay(for: entry.timestamp))?.start
            else { continue }
            byMonth[month, default: 0] += price
        }
        return (0..<12).reversed().compactMap { back in
            calendar.date(byAdding: .month, value: -back, to: thisMonth).map { ($0, byMonth[$0] ?? 0) }
        }
    }

    enum PartOfDay: Int, CaseIterable, Sendable {
        case morning, afternoon, evening, night

        /// Morning 5–12, afternoon 12–17, evening 17–22, night 22–5 (clock time).
        static func of(hour: Int) -> PartOfDay {
            switch hour {
            case 5..<12: .morning
            case 12..<17: .afternoon
            case 17..<22: .evening
            default: .night
            }
        }
    }

    /// Standard drinks by weekday (1 = Sunday, as `Calendar`) and by part of the day.
    static func whenYouDrink(entries: [DrinkEntry], boundary: DayBoundary) -> (weekdays: [Int: Double], parts: [PartOfDay: Double]) {
        var weekdays: [Int: Double] = [:], parts: [PartOfDay: Double] = [:]
        for entry in entries where entry.alcoholGrams > 0 {
            let standard = DrinkMath.standardDrinks(alcoholGrams: entry.alcoholGrams)
            // The logical day's weekday: a beer at 01:00 on Saturday belongs to Friday night.
            weekdays[boundary.calendar.component(.weekday, from: boundary.logicalDay(for: entry.timestamp)), default: 0] += standard
            parts[.of(hour: boundary.calendar.component(.hour, from: entry.timestamp)), default: 0] += standard
        }
        return (weekdays, parts)
    }
}
