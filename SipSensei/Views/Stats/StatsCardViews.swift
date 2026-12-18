import Charts
import SwiftData
import SwiftUI

/// Everything the Stats cards draw from, worked out once per data change in StatsView.
/// The maths lives in `StatsCalculator`, `StatsExtras`, `Habits`, `Money` and `Sleep` (tested).
struct StatsCardData {
    var report: StatsReport
    /// The period before (the same days last month in calendar-month view).
    var previous: StatsReport
    var weekdays: [WeekdayPoint]
    /// Drinks in the shown period, and in the period before.
    var entries: [DrinkEntry]
    var previousEntries: [DrinkEntry]
    /// All loaded drinks (the last 10 weeks).
    var allEntries: [DrinkEntry]
    var summaries: [DaySummary]
    var previousSummaries: [DaySummary]
    var factors: [String: StatsExtras.DayFactors]
    var goals: DayGoals
    var boundary: DayBoundary
    var today: Date
    /// The logical days shown and the ones compared with (`StatsPeriods`).
    var periodDays: [Date]
    var previousDays: [Date]
    /// "This week" / "These 30 days" / "November so far", and the period before.
    var nowName: String
    var previousName: String
    /// Week view (not "7 days or fewer": early in a calendar month that would look like Week).
    var isWeek: Bool
    /// Year view: charts show one bar per month.
    var isYear = false
    /// Worked out once per data change (not on every scroll step): the cards only draw them.
    var habitRules: HabitRules
    var habitResults: [Habit: [HabitResult]]
    var habitTrend: [(week: Date, score: Double)]
    var moneyNow: Money.Spend
    var moneyBefore: Money.Spend
    var moneyTrend: [(week: Date, total: Double)]

    /// The cached numbers above, from the drinks and goals in this data.
    mutating func computeHabitsAndMoney() {
        let byDay = Dictionary(grouping: allEntries) { boundary.logicalDay(for: $0.timestamp) }
        let (rules, goals, boundary) = (habitRules, self.goals, self.boundary)
        let result = { (habit: Habit, day: Date) in
            Habits.result(habit, day: day, entries: byDay[day] ?? [], goalML: goals.goal(for: day), rules: rules, boundary: boundary)
        }
        let habits = Habit.allCases.filter(rules.enabled.contains)
        let weeks = StatsPeriods.trend(.days(7), count: 8, today: today, calendar: calendar)
        habitResults = Dictionary(uniqueKeysWithValues: habits.map { habit in (habit, periodDays.map { result(habit, $0) }) })
        habitTrend = weeks.compactMap { days in
            guard let start = days.first,
                  let score = Habits.score(habits.flatMap { habit in days.map { result(habit, $0) } }) else { return nil }
            return (start, score)
        }
        moneyNow = Money.spend(entries: allEntries, days: periodDays, boundary: boundary)
        moneyBefore = Money.spend(entries: allEntries, days: previousDays, boundary: boundary)
        moneyTrend = weeks.compactMap { days in days.first.map { ($0, Money.spend(entries: allEntries, days: days, boundary: boundary).total) } }
    }

    var days: Int { periodDays.count }
    var calendar: Calendar { boundary.calendar }
    var loggedPoints: [DayPoint] { report.points.filter { $0.ml != nil } }

    /// Whether a card has anything honest to show. Without it the card says
    /// "Not enough data yet" and the drop sleeps on it.
    func hasContent(_ card: StatsCard) -> Bool {
        switch card {
        case .daily, .compare, .caffeineLeft, .sleep, .challenges: true
        case .weekday: weekdays.count > 1
        case .drinkTypes, .timeOfDay, .alcohol: !entries.isEmpty
        case .caffeine: entries.contains { $0.caffeineMg > 0 }
        case .habits: !loggedPoints.isEmpty
        case .workouts:
            StatsExtras.workoutSplit(points: report.points, factors: factors, calendar: calendar).workoutDays > 0
                || StatsExtras.temperaturePoints(points: report.points, factors: factors, calendar: calendar).count >= 2
        case .money: moneyNow.hasData || moneyBefore.hasData
        }
    }
}

extension StatsCard {
    var title: LocalizedStringKey {
        switch self {
        case .daily: "Daily amount"
        case .weekday: "By weekday"
        case .drinkTypes: "What you drank"
        case .caffeine: "Caffeine"
        case .alcohol: "Alcohol"
        case .habits: "Habits"
        case .challenges: "Challenge"
        case .timeOfDay: "Routine"
        case .caffeineLeft: "Caffeine today"
        case .workouts: "Training & weather"
        case .compare: "Compare"
        case .money: "Money"
        case .sleep: "Sleep & drinking"
        }
    }

    var symbol: String {
        switch self {
        case .daily: "chart.bar.fill"
        case .weekday: "calendar"
        case .drinkTypes: "chart.pie.fill"
        case .caffeine: "cup.and.saucer.fill"
        case .alcohol: "wineglass.fill"
        case .habits: "checklist"
        case .challenges: "flag.checkered"
        case .timeOfDay: "clock.fill"
        case .caffeineLeft: "waveform.path.ecg"
        case .workouts: "figure.run"
        case .compare: "arrow.left.arrow.right"
        case .money: "banknote.fill"
        case .sleep: "bed.double.fill"
        }
    }
}

/// A card's heading: its name, a lock for Premium cards, and an ⓘ when it has one.
struct StatsCardTitle: View {
    var card: StatsCard
    var info: LocalizedStringResource?

    var body: some View {
        HStack(spacing: 6) {
            if let info {
                InfoHeader(card.title, info: info)
            } else {
                Text(card.title)
            }
            if card.isPremium {
                PremiumLock()
                PremiumSeal()
            }
        }
    }
}

/// Marks something Premium while it's locked; gone once Premium is unlocked.
struct PremiumLock: View {
    var body: some View {
        if !PremiumAccess.isUnlocked(.stats) {
            Image(systemName: "lock.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Premium")
        }
    }
}

/// Cards drawn outside StatsView (11 Nov 2026). Each draws only what `StatsCardData` holds.
enum StatsCardViews {
    static let nutrients: [Nutrient] = [.sugar, .sodium, .protein]

    /// "08:05" for minutes after the logical day's midnight (past 24:00 wraps).
    static func clock(_ minutes: Double, on day: Date) -> String {
        day.addingTimeInterval(minutes * 60).formatted(date: .omitted, time: .shortened)
    }

    /// "+12 %" / "−18 %", or nil.
    static func change(_ percent: Double?) -> String? {
        percent.map { "\($0 >= 0 ? "+" : "−")\(Int(abs($0).rounded())) %" }
    }

    static func habitName(_ habit: Habit, rules: HabitRules, data: StatsCardData) -> String {
        let time = { (minutes: Int) in
            Habits.time(minutes, on: data.today, boundary: data.boundary).formatted(date: .omitted, time: .shortened)
        }
        return switch habit {
        case .waterEarly: String(localized: "Water before \(time(rules.waterBeforeMinutes))")
        case .noLateCaffeine: String(localized: "No caffeine after \(time(rules.caffeineCutoffMinutes))")
        case .goalReached: String(localized: "Goal reached")
        case .alcoholFree: String(localized: "Alcohol-free day")
        case .steady: String(localized: "No gap over \(Int(rules.maxGapHours)) h")
        }
    }

    @ViewBuilder
    static func content(_ card: StatsCard, data: StatsCardData) -> some View {
        switch card {
        case .habits: HabitsCard(data: data)
        case .challenges: ChallengesCard(data: data)
        case .timeOfDay: RoutineCard(data: data)
        case .caffeineLeft: CaffeineTodayCard(data: data)
        case .money: MoneyCard(data: data)
        case .sleep: SleepCard(data: data)
        case .workouts:
            VStack(alignment: .leading, spacing: 12) {
                WorkoutsCard(split: StatsExtras.workoutSplit(points: data.report.points, factors: data.factors, calendar: data.calendar))
                let temperatures = StatsExtras.temperaturePoints(points: data.report.points, factors: data.factors, calendar: data.calendar)
                if temperatures.count >= 2 { TemperatureCard(points: temperatures) }
                Text("How your goal changed").font(.subheadline.bold())
                let parts = StatsExtras.goalParts(points: data.report.points, factors: data.factors, calendar: data.calendar)
                GoalChangesCard(parts: data.isYear ? StatsPeriods.monthly(parts, calendar: data.calendar) : parts,
                                days: data.days, isYear: data.isYear)
            }
        case .compare:
            VStack(alignment: .leading, spacing: 12) {
                CompareCard(data: data)
                let averages = StatsExtras.nutrientAverages(nutrients, days: data.summaries, previous: data.previousSummaries)
                if !averages.isEmpty { NutrientsCard(averages: averages) }
            }
        default: EmptyView()
        }
    }

    /// The ⓘ text of a card, or nil.
    static func info(_ card: StatsCard, halfLifeHours: Int) -> LocalizedStringResource? {
        switch card {
        case .daily: "The red mark is that day's own goal. In Month view the line is the 7-day average."
        case .caffeine: "The dashed line is 400 mg a day, the most EFSA considers safe for healthy adults. Not medical advice."
        case .alcohol: "1 standard drink = 10 g of pure alcohol. Days without any entries are skipped, not counted as alcohol-free."
        case .habits: "A day without drinks counts as no data, not as missed. Choose habits and times in Settings › Stats."
        case .challenges: "One rule for 7 or 30 days. Days without drinks don't count either way, and a missed day never ends it. Keep a 30-day challenge on 80 % of the days with data for a stamp in the Dojo."
        case .timeOfDay: "Times are averages over the days you logged; after midnight counts for the day before if your day ends later. On pace means half your goal by 15:00."
        case .caffeineLeft: "A rough estimate, not medical advice: caffeine is taken up over about 45 minutes, then halves every \(halfLifeHours) hours. People differ a lot (about 3 to 7 hours); change it in Settings › Stats."
        case .workouts: "From the suggested goal: workouts from Apple Health, temperature from the weather. With a manual goal there's nothing to show."
        case .compare: "This period against the one before. Only days with data count."
        case .money: "Only drinks with a price count, from the day you set it on a drink preset. Water is left out."
        case .sleep: "From Apple Health, if you allow it in Settings › Stats. Nights after these days against the other nights. A pattern, not proof, and not medical advice."
        default: nil
        }
    }
}

// MARK: New cards (11 Nov 2026)

/// Habits kept this period: a grid in Week view, a score per habit in Month view.
/// The weekly trend is Premium.
private struct HabitsCard: View {
    var data: StatsCardData

    var body: some View {
        let rules = data.habitRules
        let habits = Habit.allCases.filter(rules.enabled.contains)
        VStack(alignment: .leading, spacing: 12) {
            if habits.isEmpty {
                Text("No habits turned on. Choose them in Settings › Stats.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(habits, id: \.self) { habit in
                let results = data.habitResults[habit] ?? []
                let name = StatsCardViews.habitName(habit, rules: rules, data: data)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.subheadline)
                    if data.isWeek {
                        HStack(spacing: 6) {
                            ForEach(Array(zip(data.periodDays, results)), id: \.0) { day, result in
                                VStack(spacing: 2) {
                                    mark(result)
                                    Text(day.formatted(.dateTime.weekday(.narrow)))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // seven marks in one row
                    } else {
                        let score = Habits.score(results)
                        HStack {
                            ProgressView(value: score ?? 0).tint(.green)
                            Text(score.map { Format.percent($0) } ?? "–").font(.caption).monospacedDigit()
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue(String(localized: "Kept on \(results.filter { $0 == .kept }.count) of \(results.filter { $0 != .noData }.count) days"))
            }
            if !habits.isEmpty {
                if PremiumAccess.isUnlocked(.stats) {
                    trend
                } else {
                    PremiumLink("Premium: how your habits change over 8 weeks")
                        .font(.caption)
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// Kept, missed (a different shape, not only colour) or no data.
    @ViewBuilder
    private func mark(_ result: HabitResult) -> some View {
        switch result {
        case .kept: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .missed: Image(systemName: "xmark.circle").foregroundStyle(.secondary)
        case .noData: Image(systemName: "minus").foregroundStyle(.tertiary)
        }
    }

    /// All habits together, per week, the last 8 weeks.
    private var trend: some View {
        let scores = data.habitTrend
        return VStack(alignment: .leading, spacing: 4) {
            Text("Kept per week, last 8 weeks").font(.caption).foregroundStyle(.secondary)
            Chart(scores, id: \.0) { week, score in
                LineMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Kept", score))
                    .foregroundStyle(Color.green)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                PointMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Kept", score))
                    .foregroundStyle(Color.green)
            }
            .chartYScale(domain: 0...1)
            .chartYAxis {
                AxisMarks(values: [0, 0.5, 1]) { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(Format.percent(v)) } }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 80)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel("Habits kept per week")
            .accessibilityValue(scores.last.map { Format.percent($0.1) } ?? "")
        }
    }
}

/// When you drink: each drink as a dot by time of day (Week), or drinks per hour
/// (Month); typical first and last drink; on pace by 15:00.
private struct RoutineCard: View {
    var data: StatsCardData

    var body: some View {
        let times = data.entries.map { (day: data.boundary.logicalDay(for: $0.timestamp),
                                         hour: StatsExtras.minutes(of: $0, boundary: data.boundary) / 60, ml: $0.volumeML) }
        let earliest = min(6, (times.map(\.hour).min() ?? 6).rounded(.down))
        let latest = max(24, (times.map(\.hour).max() ?? 24).rounded(.up))
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if data.isWeek {
                    Chart(Array(times.enumerated()), id: \.offset) { _, time in
                        PointMark(x: .value("Time", time.hour), y: .value("Day", time.day.formatted(.dateTime.weekday(.abbreviated))))
                            .symbolSize(by: .value("Amount", time.ml))
                            .foregroundStyle(DrinkTint.water.color)
                    }
                    .chartSymbolSizeScale(range: 30...160)
                    .chartLegend(.hidden)
                    .frame(height: 170)
                } else {
                    let perHour = Dictionary(grouping: times) { $0.hour.rounded(.down) }.map { (hour: $0.key, count: $0.value.count) }
                    Chart(perHour, id: \.hour) { slot in
                        RectangleMark(xStart: .value("From", slot.hour + 0.1), xEnd: .value("To", slot.hour + 0.9),
                                      yStart: .value("Drinks", 0), yEnd: .value("Drinks", slot.count))
                            .foregroundStyle(DrinkTint.water.color)
                            .cornerRadius(2)
                    }
                    .frame(height: 130)
                }
            }
            .chartXScale(domain: earliest...latest)
            .chartXAxis {
                AxisMarks(values: Array(stride(from: earliest, through: latest, by: 6))) { value in
                    AxisGridLine()
                    AxisValueLabel { if let h = value.as(Double.self) { Text(StatsCardViews.clock(h * 60, on: data.today)) } }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel(data.isWeek ? "Your drinks by time of day, one row per day" : "Drinks per hour of the day")
            FirstLastCard(data: data)
            PaceCard(check: StatsExtras.paceAt(hour: 15, entries: data.entries, points: data.report.points,
                                               boundary: data.boundary, now: .now))
        }
        .padding(.vertical, 4)
    }
}

/// The caffeine curve through today (yesterday's late coffee included), with
/// now and bedtime. Bedtime from Apple Health sleep if allowed, else the setting.
private struct CaffeineTodayCard: View {
    var data: StatsCardData
    @AppStorage(SettingsKey.caffeineSpeed) private var speedRaw: String?
    @AppStorage(SettingsKey.bedtimeMinutes) private var bedtimeSetting = 23 * 60
    @AppStorage(SettingsKey.useHealthSleep) private var useHealthSleep = false
    @State private var healthBedtime: Int?

    var body: some View {
        let speed = CaffeineSpeed.stored(speedRaw)
        let dayStart = data.boundary.interval(forLogicalDay: data.today).start
        let bedtime = Sleep.bedtime(healthBedtime ?? bedtimeSetting, on: data.today, boundary: data.boundary)
        let end = max(bedtime, .now).addingTimeInterval(3600)
        let recent = data.allEntries.filter { $0.timestamp >= dayStart.addingTimeInterval(-24 * 3600) && $0.caffeineMg > 0 }
        let curve = StatsExtras.caffeineCurve(entries: recent, from: dayStart, to: end, speed: speed)
        let now = StatsExtras.caffeineLeft(entries: recent, at: .now, speed: speed)
        let atBedtime = StatsExtras.caffeineLeft(entries: recent, at: bedtime, speed: speed)
        let top = max(curve.map(\.mg).max() ?? 0, 100)
        VStack(alignment: .leading, spacing: 6) {
            StackedValue("Now, roughly", value: Format.mg(now))
            StackedValue(healthBedtime == nil ? "At bedtime (\(bedtime.formatted(date: .omitted, time: .shortened)))"
                                              : "At your usual bedtime (\(bedtime.formatted(date: .omitted, time: .shortened)))",
                         value: Format.mg(atBedtime))
            Chart {
                ForEach(curve) { point in
                    AreaMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                        .foregroundStyle(DrinkTint.coffee.color.opacity(0.25))
                    LineMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                        .foregroundStyle(DrinkTint.coffee.color)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                RuleMark(x: .value("Now", Date.now))
                    .foregroundStyle(.secondary)
                RuleMark(x: .value("Bedtime", bedtime))
                    .foregroundStyle(.primary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        Image(systemName: "bed.double.fill").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartYScale(domain: 0...(top * 1.2))
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.hour()) }
            }
            .chartYAxisLabel("mg")
            .frame(height: 130)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel("Estimated caffeine through the day")
            .accessibilityValue(String(localized: "About \(Format.mg(now)) now, \(Format.mg(atBedtime)) at bedtime"))
            Text("Rough estimate. Not medical advice.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .task(id: useHealthSleep) {
            guard useHealthSleep, !AppEnvironment.isUITest else { healthBedtime = nil; return }
            let from = data.calendar.date(byAdding: .day, value: -14, to: .now) ?? .now
            let nights = Sleep.nights(from: await HealthReader.shared.asleepIntervals(in: DateInterval(start: from, end: .now)))
            healthBedtime = Sleep.usualBedtimeMinutes(nights, calendar: data.calendar)
        }
    }
}

/// Premium: spending on drinks other than water, saved against the period before
/// and the usual spend, per drink with "skip one a week", and an 8-week trend.
private struct MoneyCard: View {
    var data: StatsCardData
    @AppStorage(SettingsKey.currencyCode) private var currency = Locale.current.currency?.identifier ?? "CHF"
    @AppStorage(SettingsKey.usualWeeklySpend) private var usual = 0.0
    /// The drink tapped to see what skipping it would have saved.
    @State private var skipped: String?
    @State private var showPage = false

    var body: some View {
        let now = data.moneyNow, before = data.moneyBefore, trend = data.moneyTrend
        let saved = Money.saved(spent: now.total, before: before.total)
        VStack(alignment: .leading, spacing: 8) {
            Text(money(now.total))
                .font(.title2.bold())
                .monospacedDigit()
            if before.hasData {
                Text(saved >= 0 ? "Saved \(money(saved)) compared with \(data.previousName)"
                                : "\(money(-saved)) more than \(data.previousName)")
                    .font(.subheadline)
            }
            if let vsUsual = Money.savedVsUsual(spent: now.total, usualPerWeek: usual, days: data.days) {
                Text(vsUsual >= 0 ? "Saved \(money(vsUsual)) against your usual \(money(usual)) a week"
                                  : "\(money(-vsUsual)) over your usual \(money(usual)) a week")
                    .font(.subheadline)
            }
            Chart(trend, id: \.0) { week, total in
                BarMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Spent", total))
                    .foregroundStyle(DrinkTint.juice.color.opacity(week == trend.last?.0 ? 1 : 0.5))
                    .cornerRadius(3)
            }
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(money(v)) } }
                }
            }
            .frame(height: 90)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityLabel("Spent per week, last 8 weeks")
            ForEach(now.byDrink.prefix(5), id: \.name) { drink in
                Button {
                    withAnimation { skipped = skipped == drink.name ? nil : drink.name }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(drink.name)
                            Spacer()
                            Text(money(drink.total)).monospacedDigit()
                        }
                        .font(.subheadline)
                        Text("Skip one a week: \(money(Money.skipOneAWeekPerMonth(averagePrice: drink.averagePrice))) a month")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if skipped == drink.name {
                            Text("Without it: \(money(now.total - drink.total))")
                                .font(.caption.bold())
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows what skipping it would have saved")
            }
            if now.unpriced > 0 {
                Text("Drinks without a price, not counted: \(now.unpriced)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            // A sheet, not a navigation link: a link would make the whole card one row.
            Button("By month, budget and this year", systemImage: "chart.bar.xaxis") { showPage = true }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .tint(Dojo.ink)
                .accessibilityIdentifier("openMoneyPage")
                .sheet(isPresented: $showPage) {
                    NavigationStack {
                        MoneyPage(boundary: data.boundary)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showPage = false } } }
                    }
                }
        }
        .padding(.vertical, 4)
    }

    private func money(_ value: Double) -> String { value.formatted(.currency(code: currency)) }
}

/// Premium: sleep from Apple Health after late caffeine, alcohol or a goal day,
/// against the other nights. A pattern, not proof.
private struct SleepCard: View {
    var data: StatsCardData
    @AppStorage(SettingsKey.useHealthSleep) private var useHealthSleep = false
    @State private var nights: [Sleep.Night]?
    /// Worked out when the nights or the drinks change, not on every redraw.
    @State private var groups: [Sleep.Comparison] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !useHealthSleep {
                Text("Turn on \"Use sleep from Apple Health\" in Settings › Stats to compare your nights.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if nights != nil {
                let rules = data.habitRules
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("")
                        Text("Those nights").font(.caption.bold())
                        Text("Other nights").font(.caption.bold())
                    }
                    ForEach(groups, id: \.group) { group in
                        GridRow {
                            Text(name(group.group, rules: rules)).foregroundStyle(.secondary)
                            Text(hours(group.thoseNights)).monospacedDigit()
                            Text(hours(group.otherNights)).monospacedDigit()
                        }
                    }
                }
                .font(.subheadline)
                Text("Each needs at least \(Sleep.minimumNights) nights. A pattern, not proof.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .padding(.vertical, 4)
        .task(id: useHealthSleep) {
            guard useHealthSleep, !AppEnvironment.isUITest else { nights = []; return }
            // Stats keeps 10 weeks of drinks, so 10 weeks of nights.
            let from = data.calendar.date(byAdding: .day, value: -70, to: .now) ?? .now
            nights = Sleep.nights(from: await HealthReader.shared.asleepIntervals(in: DateInterval(start: from, end: .now)))
        }
        .onChange(of: [nights?.count ?? -1, data.allEntries.count, data.habitRules.caffeineCutoffMinutes], initial: true) {
            groups = Sleep.compare(nights: nights ?? [], entries: data.allEntries, goals: data.goals, rules: data.habitRules,
                                   boundary: data.boundary)
        }
    }

    private func name(_ group: Sleep.Group, rules: HabitRules) -> String {
        switch group {
        case .lateCaffeine:
            let time = Habits.time(rules.caffeineCutoffMinutes, on: data.today, boundary: data.boundary)
            return String(localized: "After caffeine after \(time.formatted(date: .omitted, time: .shortened))")
        case .alcohol: return String(localized: "After alcohol")
        case .goalDay: return String(localized: "After a goal day")
        }
    }

    private func hours(_ value: Double?) -> String {
        value.map { Duration.seconds($0 * 3600).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)) } ?? "–"
    }
}

// MARK: Parts of merged cards

private struct FirstLastCard: View {
    var data: StatsCardData

    var body: some View {
        if let times = StatsExtras.firstAndLast(entries: data.entries, boundary: data.boundary) {
            StatTileRow {
                StatTile(title: "First drink", value: StatsCardViews.clock(times.first, on: data.today), symbol: "sunrise.fill")
                StatTile(title: "Last drink", value: StatsCardViews.clock(times.last, on: data.today), symbol: "moon.fill")
            }
            .padding(.vertical, 4)
        }
    }
}

private struct PaceCard: View {
    var check: StatsExtras.PaceCheck

    var body: some View {
        let total = check.ahead + check.behind
        VStack(alignment: .leading, spacing: 6) {
            Text("On pace at 3 pm on \(check.ahead) of \(total) days")
                .font(.subheadline)
            ProgressView(value: total > 0 ? Double(check.ahead) / Double(total) : 0)
        }
        .padding(.vertical, 4)
    }
}

private struct WorkoutsCard: View {
    var split: StatsExtras.WorkoutSplit

    var body: some View {
        StatTileRow {
            StatTile(title: "Workout days", value: split.workout.map { Format.volume($0) } ?? "–", symbol: "figure.run")
            StatTile(title: "Rest days", value: split.rest.map { Format.volume($0) } ?? "–", symbol: "bed.double.fill")
        }
        .padding(.vertical, 4)
    }
}

private struct TemperatureCard: View {
    var points: [StatsExtras.TemperaturePoint]

    var body: some View {
        Chart(points) { point in
            PointMark(x: .value("°C", point.tempC), y: .value("ml", point.ml))
                .foregroundStyle(Color.accentColor)
        }
        .chartXAxisLabel("°C")
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel { if let ml = value.as(Double.self) { Text(Format.volume(ml)) } }
            }
        }
        .frame(height: 160)
        .padding(.vertical, 6)
        .accessibilityLabel("Amount per day against the day's highest temperature")
        WeatherCredit()
    }
}

private struct NutrientsCard: View {
    var averages: [StatsExtras.NutrientAverage]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(averages) { item in
                StackedValue(LocalizedStringKey(item.nutrient.displayName),
                             value: "\(Format.amount(item.average, unit: item.nutrient.unit)) / \(String(localized: "day"))\(change(item))")
            }
            Text("Only days with nutrient data count.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func change(_ item: StatsExtras.NutrientAverage) -> String {
        guard let percent = item.changePercent else { return "" }
        return " (\(percent >= 0 ? "+" : "")\(Int(percent.rounded())) %)"
    }
}

private struct GoalChangesCard: View {
    var parts: [StatsExtras.GoalPart]
    var days: Int
    var isYear = false
    private var unit: Calendar.Component { isYear ? .month : .day }

    var body: some View {
        if parts.isEmpty {
            Text("No goals stored for these days yet.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            Chart(parts) { part in
                BarMark(x: .value("Day", part.day, unit: unit), y: .value("ml", part.base))
                    .foregroundStyle(by: .value("Part", String(localized: "Base")))
                BarMark(x: .value("Day", part.day, unit: unit), y: .value("ml", part.workout))
                    .foregroundStyle(by: .value("Part", String(localized: "Workout")))
                BarMark(x: .value("Day", part.day, unit: unit), y: .value("ml", part.weather))
                    .foregroundStyle(by: .value("Part", String(localized: "Weather")))
            }
            .chartForegroundStyleScale([String(localized: "Base"): Color.accentColor.opacity(0.5),
                                        String(localized: "Workout"): Color.orange,
                                        String(localized: "Weather"): Dojo.seal])
            .chartXAxis {
                if isYear {
                    AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.narrow)) }
                } else {
                    AxisMarks(values: .stride(by: .day, count: days > 7 ? 7 : 1)) { _ in
                        AxisValueLabel(format: days > 7 ? .dateTime.day().month(.defaultDigits) : .dateTime.weekday(.narrow))
                    }
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let ml = value.as(Double.self) { Text(Format.volume(ml)) } }
                }
            }
            .frame(height: 170)
            .padding(.vertical, 6)
        }
    }
}

private struct CompareCard: View {
    var data: StatsCardData

    var body: some View {
        let now = CompanionLogic.tintTotals(entries: data.entries)
        let before = CompanionLogic.tintTotals(entries: data.previousEntries)
        let tints = DrinkTint.allCases.filter { tint in (now + before).contains { $0.tint == tint && $0.ml > 0 } }
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Text("")
                Text(data.nowName).font(.caption.bold())
                Text(data.previousName).font(.caption.bold())
            }
            row("Avg / day", data.report.averageML.map { Format.volume($0) }, data.previous.averageML.map { Format.volume($0) })
            row("Goal days", "\(data.report.goalDays)", "\(data.previous.goalDays)")
            row("Drinks", "\(data.entries.count)", "\(data.previousEntries.count)")
            row("Caffeine", Format.mg(data.report.totalCaffeineMg), Format.mg(data.previous.totalCaffeineMg))
            row("Standard drinks", Format.standardDrinks(data.report.totalStandardDrinks),
                Format.standardDrinks(data.previous.totalStandardDrinks))
            ForEach(tints, id: \.self) { tint in
                let a = now.first { $0.tint == tint }?.ml ?? 0, b = before.first { $0.tint == tint }?.ml ?? 0
                GridRow {
                    Label { Text(tint.displayName) } icon: { Circle().fill(tint.ringColor).frame(width: 8, height: 8) }
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Format.volume(a)).monospacedDigit()
                        if let change = StatsCardViews.change(StatsExtras.changePercent(now: a, before: b)) {
                            Text(change).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    Text(Format.volume(b)).monospacedDigit()
                }
            }
        }
        .font(.subheadline)
        .padding(.vertical, 4)
    }

    private func row(_ title: LocalizedStringKey, _ a: String?, _ b: String?) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(a ?? "–").monospacedDigit()
            Text(b ?? "–").monospacedDigit()
        }
    }
}

// MARK: Edit mode and sharing

/// Edit mode's tray: hidden cards to add back. Future Premium ones show a lock
/// but can be added for now.
struct AddCardsTray: View {
    var cards: [StatsCard]
    var add: (StatsCard) -> Void

    var body: some View {
        if cards.isEmpty {
            Text("Every card is shown.")
                .foregroundStyle(.secondary)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(cards) { card in
                    Button {
                        add(card)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(.green)
                            Text(card.title)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            if card.isPremium { PremiumLock() }
                            Spacer(minLength: 0)
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary, in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(.borderless)
                    .tint(.primary)
                    .accessibilityLabel(Text("Add \(Text(card.title))"))
                    .accessibilityIdentifier("addCard-\(card.rawValue)")
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct SharedCard: Identifiable {
    let id = UUID()
    var image: UIImage
    var title: LocalizedStringKey
}

/// A preview of the card image with the share button.
struct SharedCardSheet: View {
    var shared: SharedCard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Image(uiImage: shared.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 12))
                    .shadow(radius: 6)
                    .padding()
                    .accessibilityLabel(Text(shared.title))
            }
            .navigationTitle("Share card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    let image = Image(uiImage: shared.image)
                    ShareLink(item: image, preview: SharePreview(Text(shared.title), image: image))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
