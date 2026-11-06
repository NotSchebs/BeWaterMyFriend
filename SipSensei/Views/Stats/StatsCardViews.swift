import Charts
import SwiftData
import SwiftUI

/// Everything the Stats cards draw from, worked out once per update in StatsView.
/// The maths lives in `StatsCalculator` and `StatsExtras` (tested).
struct StatsCardData {
    var report: StatsReport
    /// The period before, for Compare and Nutrients.
    var previous: StatsReport
    var weekdays: [WeekdayPoint]
    /// Drinks in the shown period.
    var entries: [DrinkEntry]
    /// All loaded drinks (the last 10 weeks).
    var allEntries: [DrinkEntry]
    var summaries: [DaySummary]
    var previousSummaries: [DaySummary]
    var factors: [String: StatsExtras.DayFactors]
    var dojo: DojoStats
    var rankGoalDays: Int
    var goals: DayGoals
    var boundary: DayBoundary
    var today: Date
    var days: Int

    var calendar: Calendar { boundary.calendar }
    var loggedPoints: [DayPoint] { report.points.filter { $0.ml != nil } }

    /// Whether a card has anything honest to show. Without it the card is left
    /// out (and shows "Not enough data yet" while editing).
    func hasContent(_ card: StatsCard) -> Bool {
        switch card {
        case .daily, .calendar, .belt, .streak, .goalChanges, .custom, .compare, .caffeineLeft: true
        case .weekly: days >= 30
        case .weekday: weekdays.count > 1
        case .drinkTypes, .timeOfDay, .waterShare, .drinkCount: !entries.isEmpty
        case .caffeine, .lastCaffeine: entries.contains { $0.caffeineMg > 0 }
        case .alcohol: !entries.isEmpty
        case .bestDay: report.bestDay != nil
        case .firstLast: !entries.isEmpty
        case .pace: loggedPoints.count >= 2
        case .weekend: StatsExtras.weekendSplit(points: report.points, calendar: calendar).weekend != nil
        case .alcoholFree: !loggedPoints.isEmpty
        case .nutrients: !StatsExtras.nutrientAverages(StatsCardViews.nutrients, days: summaries, previous: []).isEmpty
        case .workouts: StatsExtras.workoutSplit(points: report.points, factors: factors, calendar: calendar).workoutDays > 0
        case .temperature: StatsExtras.temperaturePoints(points: report.points, factors: factors, calendar: calendar).count >= 2
        case .year: true
        }
    }
}

extension StatsCard {
    var title: LocalizedStringKey {
        switch self {
        case .daily: "Daily amount"
        case .weekly: "Weekly average"
        case .weekday: "By weekday"
        case .drinkTypes: "What you drank"
        case .caffeine: "Caffeine"
        case .alcohol: "Alcohol"
        case .bestDay: "Records"
        case .streak: "Goal-day streak"
        case .timeOfDay: "Time of day"
        case .firstLast: "First and last drink"
        case .waterShare: "Water share"
        case .calendar: "Calendar"
        case .pace: "Pace check"
        case .weekend: "Weekdays vs. weekend"
        case .drinkCount: "Drinks per day"
        case .lastCaffeine: "Latest caffeine"
        case .belt: "Belt progress"
        case .year: "Year"
        case .workouts: "Drinking and workouts"
        case .temperature: "Drinking and temperature"
        case .caffeineLeft: "Caffeine left"
        case .alcoholFree: "Alcohol-free days"
        case .nutrients: "Nutrients"
        case .goalChanges: "How your goal changed"
        case .compare: "Compare"
        case .custom: "Custom"
        }
    }

    var symbol: String {
        switch self {
        case .daily: "chart.bar.fill"
        case .weekly: "calendar.badge.clock"
        case .weekday: "calendar"
        case .drinkTypes: "chart.pie.fill"
        case .caffeine, .lastCaffeine: "cup.and.saucer.fill"
        case .alcohol: "wineglass.fill"
        case .bestDay: "trophy.fill"
        case .streak: "flame.fill"
        case .timeOfDay: "sun.horizon.fill"
        case .firstLast: "clock.fill"
        case .waterShare: "drop.fill"
        case .calendar: "square.grid.3x3.fill"
        case .pace: "gauge.with.dots.needle.50percent"
        case .weekend: "beach.umbrella.fill"
        case .drinkCount: "number"
        case .belt: "figure.martial.arts"
        case .year: "calendar.day.timeline.left"
        case .workouts: "figure.run"
        case .temperature: "thermometer.medium"
        case .caffeineLeft: "waveform.path.ecg"
        case .alcoholFree: "leaf.fill"
        case .nutrients: "list.bullet.rectangle.fill"
        case .goalChanges: "target"
        case .compare: "arrow.left.arrow.right"
        case .custom: "slider.horizontal.3"
        }
    }
}

/// A card's heading: its name, a lock for future Premium cards, and an ⓘ when it has one.
struct StatsCardTitle: View {
    var card: StatsCard
    var info: Text?

    var body: some View {
        HStack(spacing: 6) {
            if let info {
                InfoHeader(card.title, info: info)
            } else {
                Text(card.title)
            }
            if card.isPremium {
                PremiumLock()
            }
        }
    }
}

/// Marks a future Premium card. Nothing is locked yet; it only shows testers which ones.
struct PremiumLock: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Premium later")
    }
}

/// The new cards' contents (6 Nov 2026). Each draws only what `StatsCardData` holds.
enum StatsCardViews {
    static let nutrients: [Nutrient] = [.sugar, .sodium, .protein]

    /// "08:05" for minutes after the logical day's midnight (past 24:00 wraps).
    static func clock(_ minutes: Double, on day: Date) -> String {
        day.addingTimeInterval(minutes * 60).formatted(date: .omitted, time: .shortened)
    }

    @ViewBuilder
    static func content(_ card: StatsCard, data: StatsCardData, periodName: String) -> some View {
        switch card {
        case .streak: StreakCard(dojo: data.dojo)
        case .timeOfDay: TimeOfDayCard(parts: StatsExtras.dayParts(entries: data.entries, calendar: data.calendar))
        case .firstLast: FirstLastCard(data: data)
        case .waterShare: WaterShareCard(share: StatsExtras.waterShare(entries: data.entries) ?? 0)
        case .calendar: MonthHeatmapCard(data: data)
        case .pace: PaceCard(check: StatsExtras.paceAt(hour: 15, entries: data.entries, points: data.report.points,
                                                       boundary: data.boundary, now: .now))
        case .weekend: WeekendCard(split: StatsExtras.weekendSplit(points: data.report.points, calendar: data.calendar))
        case .drinkCount: DrinkCountCard(count: StatsExtras.drinkCount(entries: data.entries, loggedDays: data.report.loggedDays))
        case .lastCaffeine: LastCaffeineCard(data: data)
        case .belt: BeltCard(progress: StatsExtras.beltProgress(rankGoalDays: data.rankGoalDays), rankGoalDays: data.rankGoalDays)
        case .bestDay: RecordsCard(data: data)
        case .year: YearHeatmapCard(goals: data.goals, boundary: data.boundary, today: data.today)
        case .workouts: WorkoutsCard(split: StatsExtras.workoutSplit(points: data.report.points, factors: data.factors,
                                                                     calendar: data.calendar))
        case .temperature: TemperatureCard(points: StatsExtras.temperaturePoints(points: data.report.points, factors: data.factors,
                                                                                calendar: data.calendar))
        case .caffeineLeft: CaffeineLeftCard(data: data)
        case .alcoholFree: AlcoholFreeCard(run: StatsExtras.alcoholFree(points: data.report.points))
        case .nutrients: NutrientsCard(averages: StatsExtras.nutrientAverages(nutrients, days: data.summaries,
                                                                              previous: data.previousSummaries),
                                       periodName: periodName)
        case .goalChanges: GoalChangesCard(parts: StatsExtras.goalParts(points: data.report.points, factors: data.factors,
                                                                        calendar: data.calendar), days: data.days)
        case .compare: CompareCard(now: data.report, before: data.previous, nowCount: data.entries.count,
                                   beforeCount: data.previousSummaries.reduce(0) { $0 + $1.entryCount }, days: data.days)
        case .custom: CustomCard(summaries: data.summaries, points: data.report.points, calendar: data.calendar, days: data.days)
        default: EmptyView()
        }
    }

    /// The ⓘ text of the new cards, or nil.
    static func info(_ card: StatsCard) -> Text? {
        switch card {
        case .streak: Text("Goal days in a row. Today only adds to a streak, it never breaks it while the day is still running.")
        case .pace: Text("An even pace spreads your goal from 7:00 to 22:00. At 15:00 that's about half of it. Only days you logged count.")
        case .firstLast, .lastCaffeine: Text("The average time over the days you logged. After midnight counts for the day before if your day ends later.")
        case .drinkCount: Text("The typical glass is the middle amount of all your drinks, so one big bottle doesn't move it.")
        case .alcoholFree: Text("Days you logged without alcohol, in a row. Days without any entries are skipped, not counted.")
        case .caffeineLeft: Text("A rough estimate, not medical advice: caffeine halves about every 5 hours, but this differs a lot from person to person (2 to 10 hours).")
        case .workouts, .temperature, .goalChanges: Text("From the suggested goal: workouts from Apple Health, temperature from the weather. With a manual goal there's nothing to show.")
        case .year: Text("The last 365 days. Darker means more of that day's goal.")
        case .weekend: Text("Average per logged day. Saturday and Sunday count as the weekend.")
        default: nil
        }
    }
}

// MARK: Free cards

private struct BigNumber: View {
    var value: String
    var caption: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct StreakCard: View {
    var dojo: DojoStats

    var body: some View {
        StatTileRow {
            BigNumber(value: String(localized: "\(dojo.currentStreak) days"), caption: "Current streak")
            BigNumber(value: String(localized: "\(dojo.bestStreak) days"), caption: "Best streak")
        }
        .padding(.vertical, 4)
    }
}

private struct TimeOfDayCard: View {
    var parts: [StatsExtras.DayPart: Double]

    private func name(_ part: StatsExtras.DayPart) -> String {
        switch part {
        case .morning: String(localized: "Morning")
        case .afternoon: String(localized: "Afternoon")
        case .evening: String(localized: "Evening")
        case .night: String(localized: "Night")
        }
    }

    var body: some View {
        let total = max(parts.values.reduce(0, +), 1)
        Chart(StatsExtras.DayPart.allCases, id: \.self) { part in
            BarMark(x: .value("Share", (parts[part] ?? 0) / total), y: .value("Part", name(part)))
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(4)
                .annotation(position: .trailing) {
                    Text(Format.percent((parts[part] ?? 0) / total)).font(.caption).foregroundStyle(.secondary)
                }
        }
        .chartXAxis(.hidden)
        .chartXScale(domain: 0...1.2)
        .frame(height: 130)
        .padding(.vertical, 4)
        .accessibilityLabel("Share of your drinks by time of day")
    }
}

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

private struct WaterShareCard: View {
    var share: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(Format.percent(share)) plain or sparkling water")
                .font(.subheadline)
            ProgressView(value: min(share, 1))
                .tint(DrinkTint.water.color)
        }
        .padding(.vertical, 4)
    }
}

private struct MonthHeatmapCard: View {
    var data: StatsCardData

    var body: some View {
        let calendar = data.calendar
        let byDay = Dictionary(Summaries.daily(entries: data.allEntries, boundary: data.boundary).map { ($0.day, $0) },
                               uniquingKeysWith: { a, _ in a })
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        VStack(alignment: .leading, spacing: 6) {
            Text(data.today.formatted(.dateTime.month(.wide).year()))
                .font(.subheadline.bold())
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(CalendarGrid.weekdaySymbols(calendar: calendar), id: \.self) { symbol in
                    Text(symbol).font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(Array(CalendarGrid.cells(forMonthContaining: data.today, calendar: calendar).enumerated()), id: \.offset) { _, day in
                    if let day {
                        let progress = byDay[day].map { $0.progress(goalML: data.goals.goal(for: day)) }
                        RoundedRectangle(cornerRadius: 4)
                            .fill(progress.map { Color.accentColor.opacity(0.15 + 0.85 * min($0, 1)) } ?? Color.secondary.opacity(0.1))
                            .frame(height: 26)
                            .overlay {
                                Text("\(calendar.component(.day, from: day))")
                                    .font(.caption2)
                                    .foregroundStyle((progress ?? 0) >= 0.6 ? Color.white : Color.primary)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(day.formatted(date: .abbreviated, time: .omitted))
                            .accessibilityValue(progress.map { Format.percent($0) } ?? String(localized: "No data"))
                    } else {
                        Color.clear.frame(height: 26)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.vertical, 4)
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

private struct WeekendCard: View {
    var split: (weekday: Double?, weekend: Double?)

    var body: some View {
        StatTileRow {
            StatTile(title: "Weekdays", value: split.weekday.map { Format.volume($0) } ?? "–", symbol: "briefcase.fill")
            StatTile(title: "Weekend", value: split.weekend.map { Format.volume($0) } ?? "–", symbol: "beach.umbrella.fill")
        }
        .padding(.vertical, 4)
    }
}

private struct DrinkCountCard: View {
    var count: StatsExtras.DrinkCount?

    var body: some View {
        if let count {
            StatTileRow {
                StatTile(title: "Drinks per day", value: count.perDay.formatted(.number.precision(.fractionLength(0...1))),
                         symbol: "number")
                StatTile(title: "Typical glass", value: Format.volume(count.typicalML), symbol: "takeoutbag.and.cup.and.straw.fill")
            }
            .padding(.vertical, 4)
        }
    }
}

private struct LastCaffeineCard: View {
    var data: StatsCardData

    var body: some View {
        if let time = StatsExtras.lastCaffeine(entries: data.entries, boundary: data.boundary) {
            BigNumber(value: StatsCardViews.clock(time, on: data.today), caption: "Average time of the last coffee, tea or energy drink")
                .padding(.vertical, 4)
        }
    }
}

private struct BeltCard: View {
    var progress: (belt: Belt, next: Belt?, daysLeft: Int)
    var rankGoalDays: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(progress.belt.title)
                .font(.subheadline.bold())
            if let next = progress.next {
                let start = progress.belt.requiredGoalDays
                ProgressView(value: Double(rankGoalDays - start), total: Double(max(next.requiredGoalDays - start, 1)))
                Text("\(progress.daysLeft) goal days to the \(next.nameInSentence)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("The highest rank. Oss!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The old "Best day", grown into a small record board.
private struct RecordsCard: View {
    var data: StatsCardData

    var body: some View {
        VStack(spacing: 8) {
            if let best = data.report.bestDay, let ml = best.ml {
                StackedValue("Best day", value: "\(best.day.formatted(.dateTime.weekday(.abbreviated).day().month())) · \(Format.volume(ml))")
            }
            if let most = StatsExtras.mostDrinks(entries: data.entries, boundary: data.boundary) {
                StackedValue("Most drinks", value: "\(most.day.formatted(.dateTime.weekday(.abbreviated).day().month())) · \(most.count)")
            }
            StackedValue("Best streak", value: String(localized: "\(data.dojo.bestStreak) days"))
        }
    }
}

// MARK: Premium cards (unlocked for now)

/// The last 365 days. Loads its own drinks, and only while it's on screen,
/// because Stats otherwise keeps only 10 weeks in memory (performance).
private struct YearHeatmapCard: View {
    var goals: DayGoals
    var boundary: DayBoundary
    var today: Date
    @Environment(\.modelContext) private var context
    @State private var progress: [Date: Double]?

    var body: some View {
        let calendar = boundary.calendar
        let start = calendar.date(byAdding: .day, value: -364, to: today) ?? today
        // Columns are weeks, starting on the week of `start`.
        let firstColumnStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        Canvas { canvas, size in
            let columns = 53.0
            let cell = min(size.width / columns, size.height / 7)
            for offset in 0..<365 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
                let index = calendar.dateComponents([.day], from: firstColumnStart, to: day).day ?? 0
                let rect = CGRect(x: Double(index / 7) * cell, y: Double(index % 7) * cell, width: cell - 1, height: cell - 1)
                let color = progress?[day].map { Color.accentColor.opacity(0.2 + 0.8 * min($0, 1)) } ?? Color.secondary.opacity(0.12)
                canvas.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(color))
            }
        }
        .frame(height: 64)
        .padding(.vertical, 6)
        .accessibilityElement()
        .accessibilityLabel("The last 365 days")
        .accessibilityValue(progress.map { values in
            String(localized: "\(values.filter { $0.value >= 1 }.count) goal days, \(values.count) days logged")
        } ?? "")
        .task(id: today) { load(from: start) }
    }

    private func load(from start: Date) {
        let begin = boundary.interval(forLogicalDay: start).start
        let descriptor = FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= begin })
        let entries = (try? context.fetch(descriptor)) ?? []
        progress = Dictionary(Summaries.daily(entries: entries, boundary: boundary).map { ($0.day, $0.progress(goalML: goals.goal(for: $0.day))) },
                              uniquingKeysWith: { a, _ in a })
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

private struct CaffeineLeftCard: View {
    var data: StatsCardData

    var body: some View {
        let dayStart = data.boundary.interval(forLogicalDay: data.today).start
        let now = Date.now
        // Yesterday's late coffee still counts in the morning.
        let recent = data.allEntries.filter { $0.timestamp >= dayStart.addingTimeInterval(-24 * 3600) && $0.caffeineMg > 0 }
        let curve = StatsExtras.caffeineCurve(entries: recent, from: dayStart, to: max(now, dayStart))
        let left = StatsExtras.caffeineLeft(entries: recent, at: now)
        VStack(alignment: .leading, spacing: 6) {
            Text("About \(Format.mg(left)) now (rough estimate)")
                .font(.subheadline)
            Chart(curve) { point in
                AreaMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                    .foregroundStyle(DrinkTint.coffee.color.opacity(0.3))
                LineMark(x: .value("Time", point.time), y: .value("mg", point.mg))
                    .foregroundStyle(DrinkTint.coffee.color)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()) }
            }
            .chartYAxisLabel("mg")
            .frame(height: 110)
        }
        .padding(.vertical, 4)
    }
}

private struct AlcoholFreeCard: View {
    var run: (current: Int, best: Int)

    var body: some View {
        StatTileRow {
            BigNumber(value: String(localized: "\(run.current) days"), caption: "In a row now")
            BigNumber(value: String(localized: "\(run.best) days"), caption: "Longest in this period")
        }
        .padding(.vertical, 4)
    }
}

private struct NutrientsCard: View {
    var averages: [StatsExtras.NutrientAverage]
    var periodName: String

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

    var body: some View {
        if parts.isEmpty {
            Text("No goals stored for these days yet.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            Chart(parts) { part in
                BarMark(x: .value("Day", part.day, unit: .day), y: .value("ml", part.base))
                    .foregroundStyle(by: .value("Part", String(localized: "Base")))
                BarMark(x: .value("Day", part.day, unit: .day), y: .value("ml", part.workout))
                    .foregroundStyle(by: .value("Part", String(localized: "Workout")))
                BarMark(x: .value("Day", part.day, unit: .day), y: .value("ml", part.weather))
                    .foregroundStyle(by: .value("Part", String(localized: "Weather")))
            }
            .chartForegroundStyleScale([String(localized: "Base"): Color.accentColor.opacity(0.5),
                                        String(localized: "Workout"): Color.orange,
                                        String(localized: "Weather"): Dojo.seal])
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days > 7 ? 7 : 1)) { _ in
                    AxisValueLabel(format: days > 7 ? .dateTime.day().month(.defaultDigits) : .dateTime.weekday(.narrow))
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
    var now: StatsReport
    var before: StatsReport
    var nowCount: Int
    var beforeCount: Int
    var days: Int

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Text("")
                Text(days > 7 ? LocalizedStringKey("These 30 days") : "This week").font(.caption.bold())
                Text(days > 7 ? LocalizedStringKey("30 days before") : "Week before").font(.caption.bold())
            }
            row("Avg / day", now.averageML.map { Format.volume($0) }, before.averageML.map { Format.volume($0) })
            row("Goal days", "\(now.goalDays)", "\(before.goalDays)")
            row("Drinks", "\(nowCount)", "\(beforeCount)")
            row("Caffeine", Format.mg(now.totalCaffeineMg), Format.mg(before.totalCaffeineMg))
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

/// Pick a value; the range follows the Week / Month switch.
private struct CustomCard: View {
    var summaries: [DaySummary]
    var points: [DayPoint]
    var calendar: Calendar
    var days: Int
    @AppStorage(SettingsKey.statsCustomMetric) private var metricRaw = StatsExtras.CustomMetric.allFluid.rawValue

    private var metric: StatsExtras.CustomMetric { StatsExtras.CustomMetric(rawValue: metricRaw) ?? .allFluid }

    private func name(_ metric: StatsExtras.CustomMetric) -> String {
        switch metric {
        case .water: String(localized: "Counts toward the goal")
        case .allFluid: String(localized: "All fluid")
        case .caffeine: String(localized: "Caffeine")
        case .alcohol: String(localized: "Standard drinks")
        case .sugar: String(localized: "Sugar")
        case .drinks: String(localized: "Number of drinks")
        }
    }

    private func label(_ value: Double) -> String {
        switch metric {
        case .water, .allFluid: Format.volume(value)
        case .caffeine: Format.mg(value)
        case .alcohol: Format.standardDrinks(value)
        case .sugar: Format.amount(value, unit: "g")
        case .drinks: value.formatted()
        }
    }

    var body: some View {
        let byDay = Dictionary(summaries.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        let values = points.map { ($0.day, byDay[$0.day].map(metric.value) ?? 0) }
        VStack(alignment: .leading, spacing: 6) {
            Picker("Value", selection: $metricRaw) {
                ForEach(StatsExtras.CustomMetric.allCases) { Text(name($0)).tag($0.rawValue) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("statsCustomMetric")
            Chart(values, id: \.0) { day, value in
                BarMark(x: .value("Day", day, unit: .day), y: .value(name(metric), value))
                    .foregroundStyle(Color.accentColor.gradient)
                    .cornerRadius(3)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: days > 7 ? 7 : 1)) { _ in
                    AxisValueLabel(format: days > 7 ? .dateTime.day().month(.defaultDigits) : .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let v = value.as(Double.self) { Text(label(v)) } }
                }
            }
            .frame(height: 150)
        }
        .padding(.vertical, 4)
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
                HStack(spacing: 4) {
                    PremiumLock()
                    Text("Premium later. Free while testing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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
