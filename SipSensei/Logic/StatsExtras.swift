import Foundation

/// The numbers behind the Stats cards added on 6 Nov 2026. Pure and tested;
/// the cards only draw them. Days without entries are "no data" everywhere.
nonisolated enum StatsExtras {
    // MARK: Time of day

    enum DayPart: CaseIterable, Sendable {
        /// 05–12, 12–17, 17–22, 22–05 by the clock.
        case morning, afternoon, evening, night

        static func of(hour: Int) -> DayPart {
            switch hour {
            case 5..<12: .morning
            case 12..<17: .afternoon
            case 17..<22: .evening
            default: .night
            }
        }
    }

    /// Fluid that counts toward the goal, per part of the day.
    static func dayParts(entries: [DrinkEntry], calendar: Calendar) -> [DayPart: Double] {
        entries.reduce(into: [:]) { parts, entry in
            parts[DayPart.of(hour: calendar.component(.hour, from: entry.timestamp)), default: 0] += entry.hydrationML
        }
    }

    /// Clock minutes after the logical day's midnight; past 24:00 when the day ends after
    /// midnight. By the clock, not elapsed time, so a daylight-saving day doesn't shift it.
    private static func minutes(of entry: DrinkEntry, boundary: DayBoundary) -> Double {
        let calendar = boundary.calendar
        let clock = calendar.dateComponents([.hour, .minute], from: entry.timestamp)
        let extraDays = calendar.dateComponents([.day], from: boundary.logicalDay(for: entry.timestamp),
                                                to: calendar.startOfDay(for: entry.timestamp)).day ?? 0
        return Double(extraDays * 1440 + (clock.hour ?? 0) * 60 + (clock.minute ?? 0))
    }

    private static func byDay(_ entries: [DrinkEntry], boundary: DayBoundary) -> [Date: [DrinkEntry]] {
        Dictionary(grouping: entries) { boundary.logicalDay(for: $0.timestamp) }
    }

    /// Average time of each day's first and last drink, in minutes after midnight.
    static func firstAndLast(entries: [DrinkEntry], boundary: DayBoundary) -> (first: Double, last: Double)? {
        let days = byDay(entries, boundary: boundary).values
        guard !days.isEmpty else { return nil }
        let firsts = days.map { $0.map { minutes(of: $0, boundary: boundary) }.min() ?? 0 }
        let lasts = days.map { $0.map { minutes(of: $0, boundary: boundary) }.max() ?? 0 }
        return (average(firsts) ?? 0, average(lasts) ?? 0)
    }

    /// Average time of each day's last drink with caffeine; nil without any.
    static func lastCaffeine(entries: [DrinkEntry], boundary: DayBoundary) -> Double? {
        let days = byDay(entries.filter { $0.caffeineMg > 0 }, boundary: boundary).values
        return average(days.map { $0.map { minutes(of: $0, boundary: boundary) }.max() ?? 0 })
    }

    // MARK: Shares and counts

    /// Plain and sparkling water's share of the fluid that counts toward the goal.
    static func waterShare(entries: [DrinkEntry]) -> Double? {
        let total = entries.reduce(0) { $0 + $1.hydrationML }
        guard total > 0 else { return nil }
        let water = entries.filter { $0.category == .water || $0.category == .sparklingWater }.reduce(0) { $0 + $1.hydrationML }
        return water / total
    }

    struct PaceCheck: Equatable, Sendable {
        var ahead = 0
        var behind = 0
    }

    /// The even pace runs from `paceStartHour` to `paceEndHour`.
    static let paceStartHour = 7.0
    static let paceEndHour = 22.0

    /// Per logged day: at `hour` o'clock, had you drunk at least an even share of
    /// that day's goal? Today only counts once that time has passed.
    static func paceAt(hour: Int, entries: [DrinkEntry], points: [DayPoint], boundary: DayBoundary, now: Date) -> PaceCheck {
        let share = (Double(hour) - paceStartHour) / (paceEndHour - paceStartHour)
        let grouped = byDay(entries, boundary: boundary)
        var check = PaceCheck()
        for point in points where point.ml != nil {
            guard let checkTime = boundary.calendar.date(byAdding: .hour, value: hour, to: point.day), checkTime <= now else { continue }
            let byThen = (grouped[point.day] ?? []).filter { $0.timestamp <= checkTime }.reduce(0) { $0 + $1.hydrationML }
            if byThen >= point.goalML * share { check.ahead += 1 } else { check.behind += 1 }
        }
        return check
    }

    static func weekendSplit(points: [DayPoint], calendar: Calendar) -> (weekday: Double?, weekend: Double?) {
        let logged = points.filter { $0.ml != nil }
        return (average(logged.filter { !calendar.isDateInWeekend($0.day) }.compactMap(\.ml)),
                average(logged.filter { calendar.isDateInWeekend($0.day) }.compactMap(\.ml)))
    }

    struct DrinkCount: Equatable, Sendable {
        var perDay: Double
        /// The median amount, so one espresso or one big bottle doesn't move it.
        var typicalML: Double
    }

    static func drinkCount(entries: [DrinkEntry], loggedDays: Int) -> DrinkCount? {
        guard !entries.isEmpty, loggedDays > 0 else { return nil }
        let sorted = entries.map(\.volumeML).sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        return DrinkCount(perDay: Double(entries.count) / Double(loggedDays), typicalML: median)
    }

    static func mostDrinks(entries: [DrinkEntry], boundary: DayBoundary) -> (day: Date, count: Int)? {
        byDay(entries, boundary: boundary).map { ($0.key, $0.value.count) }
            .max { $0.1 == $1.1 ? $0.0 > $1.0 : $0.1 < $1.1 }
    }

    static func beltProgress(rankGoalDays: Int) -> (belt: Belt, next: Belt?, daysLeft: Int) {
        let belt = Belt.belt(forGoalDays: rankGoalDays)
        return (belt, belt.next, belt.next.map { max($0.requiredGoalDays - rankGoalDays, 0) } ?? 0)
    }

    // MARK: Premium (later)

    /// Logged days in a row without alcohol, up to the latest logged day, and the
    /// longest such run in `points`. Days without entries are skipped.
    static func alcoholFree(points: [DayPoint]) -> (current: Int, best: Int) {
        var run = 0, best = 0
        for point in points where point.ml != nil {
            run = point.standardDrinks > 0 ? 0 : run + 1
            best = max(best, run)
        }
        return (run, best)
    }

    /// A rough estimate: every drink's caffeine halves every `halfLifeHours`.
    /// The real half-life differs a lot from person to person (about 2–10 h).
    /// Rough estimate (11 Nov 2026): a drink's caffeine is taken up evenly over
    /// 45 minutes, then halves every `speed.halfLifeHours`. Real time, so a
    /// daylight-saving night counts its true length. Not medical advice.
    static func caffeineLeft(entries: [DrinkEntry], at time: Date, speed: CaffeineSpeed = .average) -> Double {
        let uptake = 0.75
        return entries.reduce(0) { total, entry in
            let hours = time.timeIntervalSince(entry.timestamp) / 3600
            guard hours >= 0, entry.caffeineMg > 0 else { return total }
            return total + entry.caffeineMg * min(1, hours / uptake) * pow(0.5, max(0, hours - uptake) / speed.halfLifeHours)
        }
    }

    /// Change in percent; nil when there's nothing to compare with.
    static func changePercent(now: Double, before: Double?) -> Double? {
        guard let before, before > 0 else { return nil }
        return (now - before) / before * 100
    }

    struct CaffeinePoint: Identifiable, Equatable, Sendable {
        var time: Date
        var mg: Double
        var id: Date { time }
    }

    /// Every 15 minutes from `start` to `end`, both included.
    static func caffeineCurve(entries: [DrinkEntry], from start: Date, to end: Date, speed: CaffeineSpeed = .average) -> [CaffeinePoint] {
        stride(from: start.timeIntervalSince1970, through: end.timeIntervalSince1970, by: 15 * 60).map {
            let time = Date(timeIntervalSince1970: $0)
            return CaffeinePoint(time: time, mg: caffeineLeft(entries: entries, at: time, speed: speed))
        }
    }

    struct NutrientAverage: Identifiable, Equatable, Sendable {
        var nutrient: Nutrient
        /// Per day that had data for it.
        var average: Double
        var changePercent: Double?
        var id: Nutrient { nutrient }
    }

    /// Only nutrients some drink had data for; days without data are left out.
    static func nutrientAverages(_ nutrients: [Nutrient], days: [DaySummary], previous: [DaySummary]) -> [NutrientAverage] {
        nutrients.compactMap { nutrient in
            guard let now = average(days.compactMap { $0.nutrientTotals[nutrient] }) else { return nil }
            let before = average(previous.compactMap { $0.nutrientTotals[nutrient] })
            return NutrientAverage(nutrient: nutrient, average: now,
                                   changePercent: before.flatMap { $0 > 0 ? (now - $0) / $0 * 100 : nil })
        }
    }

    /// What a day's goal was made of (from `DayGoal`), by its day key.
    struct DayFactors: Equatable, Sendable {
        var goalML: Double
        var workoutMinutes: Double?
        var workoutML: Double?
        var maxTempC: Double?
        var heatML: Double?
        var coldML: Double?
    }

    struct WorkoutSplit: Equatable, Sendable {
        var workout: Double?
        var rest: Double?
        var workoutDays = 0
    }

    /// Average amount on days with a workout vs. without (no record = rest day).
    static func workoutSplit(points: [DayPoint], factors: [String: DayFactors], calendar: Calendar) -> WorkoutSplit {
        let logged = points.filter { $0.ml != nil }
        let isWorkout = { (point: DayPoint) in
            (factors[DayGoals.key(for: point.day, calendar: calendar)]?.workoutMinutes ?? 0) > 0
        }
        let workout = logged.filter(isWorkout)
        return WorkoutSplit(workout: average(workout.compactMap(\.ml)),
                            rest: average(logged.filter { !isWorkout($0) }.compactMap(\.ml)), workoutDays: workout.count)
    }

    struct TemperaturePoint: Identifiable, Equatable, Sendable {
        var day: Date
        var tempC: Double
        var ml: Double
        var id: Date { day }
    }

    /// Logged days with a recorded temperature.
    static func temperaturePoints(points: [DayPoint], factors: [String: DayFactors], calendar: Calendar) -> [TemperaturePoint] {
        points.compactMap { point in
            guard let ml = point.ml, let temp = factors[DayGoals.key(for: point.day, calendar: calendar)]?.maxTempC else { return nil }
            return TemperaturePoint(day: point.day, tempC: temp, ml: ml)
        }
    }

    struct GoalPart: Identifiable, Equatable, Sendable {
        var day: Date
        var base: Double
        var workout: Double
        var weather: Double
        var id: Date { day }
    }

    /// Days with a stored goal, split into base, workout extra and weather extra
    /// (heat adds, cold may too). A manual goal is all base.
    static func goalParts(points: [DayPoint], factors: [String: DayFactors], calendar: Calendar) -> [GoalPart] {
        points.compactMap { point in
            guard let f = factors[DayGoals.key(for: point.day, calendar: calendar)] else { return nil }
            let workout = f.workoutML ?? 0
            let weather = (f.heatML ?? 0) + (f.coldML ?? 0)
            return GoalPart(day: point.day, base: max(f.goalML - workout - weather, 0), workout: workout, weather: weather)
        }
    }

    /// What the custom card shows per day. Raw values are stored: never rename them.
    enum CustomMetric: String, CaseIterable, Identifiable, Sendable {
        case water, allFluid, caffeine, alcohol, sugar, drinks

        var id: String { rawValue }

        @MainActor func value(_ day: DaySummary) -> Double {
            switch self {
            case .water: day.goalFluidML
            case .allFluid: day.totalFluidML
            case .caffeine: day.caffeineMg
            case .alcohol: day.standardDrinks
            case .sugar: day.nutrientTotals[.sugar] ?? 0
            case .drinks: Double(day.entryCount)
            }
        }
    }

    // MARK: Helpers

    static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

/// Settings › "How fast caffeine wears off" (11 Nov 2026). Stored by name.
nonisolated enum CaffeineSpeed: String, CaseIterable, Sendable {
    case fast, average, slow

    /// Typical adults range from about 3 to 7 hours.
    var halfLifeHours: Double {
        switch self {
        case .fast: 3
        case .average: 5
        case .slow: 7
        }
    }

    static func stored(_ raw: String?) -> CaffeineSpeed { raw.flatMap(CaffeineSpeed.init) ?? .average }
}
