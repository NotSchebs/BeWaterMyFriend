import Charts
import SwiftData
import SwiftUI

/// Trends over the last week or month: daily amounts against the goal,
/// weekly averages, weekdays, drink types, caffeine and alcohol.
struct StatsView: View {
    /// The last 10 weeks cover every chart (30 days + the 30 before for the
    /// trend, 8 weeks of averages); older drinks aren't loaded (performance).
    @Query private var entries: [DrinkEntry]
    @Query private var dayGoals: [DayGoal]

    init() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -70, to: .now) ?? .now
        let cutoffKey = DayGoals.key(for: cutoff, calendar: .current)
        _dayGoals = Query(filter: #Predicate<DayGoal> { $0.dayKey >= cutoffKey })
        _entries = Query(filter: #Predicate<DrinkEntry> { $0.timestamp >= cutoff }, sort: \DrinkEntry.timestamp)
    }
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @State private var period = Period.week
    /// Which cards show, stored as text (`StatsLayout`). Empty = the simple default.
    @AppStorage(SettingsKey.statsCards) private var cardsStored = ""
    /// The layout being edited; nil outside edit mode. Saved on Done.
    @State private var editLayout: StatsLayout?
    private var layout: StatsLayout { StatsLayout(stored: cardsStored) }
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.prestigeBaseGoalDays) private var prestigeBase = 0

    /// Where the drop stands: a bar the user tapped, or else the spot the
    /// insight sentence is about. There's only ever one drop on the screen.
    @State private var pin: StatsCompanion.Pin?
    /// Counts taps: picks the wording and plays the landing "gulp".
    @State private var taps = 0
    /// The donut slice the drop sits in; nil = no drop there until you tap.
    @State private var donutTint: DrinkTint?
    /// Separate from `taps`, so the drop on the bar charts doesn't gulp too.
    @State private var donutTaps = 0

    /// Room above a chart for the drop's speech bubble; grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var bubbleSpace: CGFloat = 64

    enum Period: String, CaseIterable, Identifiable {
        case week = "Week", month = "Month"
        var id: String { rawValue }
        var days: Int { self == .week ? 7 : 30 }
    }

    var body: some View {
        NavigationStack {
            let boundary = DayBoundary(dayEndMinutes: dayEndMinutes)
            let today = boundary.logicalDay(for: .now)
            let goals = DayGoals.make(rows: dayGoals, todayGoal: goalML, today: today, calendar: boundary.calendar)
            let report = StatsCalculator.report(entries: entries, days: period.days, goals: goals,
                                                today: today, boundary: boundary)
            let weekdays = StatsCalculator.weekdays(report.points, calendar: boundary.calendar)
            let spot = StatsCompanion.spot(pin: pin, report: report, weekdays: weekdays, entries: entries,
                                           calendar: boundary.calendar, today: today, taps: taps,
                                           visible: layout.dropCharts)
            List {
                Section {
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { Text($0 == .week ? "Week" : "Month").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    StatTileRow {
                        StatTile(title: "Avg / day", value: report.averageML.map { Format.volume($0) } ?? "–", symbol: "drop.fill")
                        StatTile(title: "Goal days", value: "\(report.goalDays)/\(period.days)", symbol: "checkmark.seal.fill")
                        StatTile(title: "Trend", value: trendText(report.averageChangePercent), symbol: trendSymbol(report.averageChangePercent))
                    }
                    .padding(.vertical, 4)
                } header: {
                    InfoHeader(period == .week ? "Last 7 days" : "Last 30 days",
                               info: Text(period == .week ? "Trend compares the average with the week before. Days without entries are left out, not counted as zero." : "Trend compares the average with the 30 days before. Days without entries are left out, not counted as zero."))
                }

                if let editLayout {
                    Section {
                        ForEach(editLayout.order) { card in
                            editRow(card, in: editLayout)
                        }
                    } header: {
                        Text("Cards")
                    } footer: {
                        Text("Tap a card to show or hide it.")
                    }
                } else {
                    ForEach(layout.visible) { card in
                        cardSection(card, report: report, weekdays: weekdays, spot: spot, goals: goals,
                                    today: today, boundary: boundary)
                    }
                }

                Section {
                    Button(editLayout == nil ? "Edit cards" : "Done", systemImage: editLayout == nil ? "slider.horizontal.3" : "checkmark") {
                        toggleEditing()
                    }
                    .accessibilityIdentifier("statsEditCards")
                }
            }
            .dojoBackground()
            .navigationTitle("Stats")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editLayout == nil ? "Edit" : "Done") { toggleEditing() }
                        .fontWeight(editLayout == nil ? .regular : .semibold)
                }
            }
            .onChange(of: period) {
                pin = nil
                donutTint = nil
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView("No stats yet", systemImage: "chart.bar",
                                           description: Text("Log drinks for a few days to see your trends."))
                }
            }
        }
    }

    // MARK: Cards

    private func toggleEditing() {
        withAnimation {
            if let editLayout {
                cardsStored = editLayout.stored
                self.editLayout = nil
                pin = nil
                donutTint = nil
            } else {
                editLayout = layout
            }
        }
    }

    /// One card below the summary row. Cards without data draw nothing.
    @ViewBuilder
    private func cardSection(_ card: StatsCard, report: StatsReport, weekdays: [WeekdayPoint],
                             spot: StatsCompanion.Spot?, goals: DayGoals, today: Date,
                             boundary: DayBoundary) -> some View {
        switch card {
        case .daily:
                    Section {
                        dailyChart(report, spot: spot, calendar: boundary.calendar)
                    } header: {
                        InfoHeader("Daily amount", info: Text("The red mark is that day's own goal."))
                    }
        case .weekly:
            if period == .month {
                    Section {
                        weeklyChart(StatsCalculator.weeks(entries: entries, weeks: 8, goals: goals, today: today, boundary: boundary))
                    } header: {
                        InfoHeader("Weekly average", info: Text("The red band shows how far your goal moved that week, from lowest to highest."))
                    }
            }
        case .weekday:
                    if weekdays.count > 1 {
                        Section {
                            weekdayChart(weekdays, spot: spot, calendar: boundary.calendar)
                        } header: {
                            InfoHeader("By weekday", info: Text(period == .week ? "The red mark is that day's own goal."
                                                                : "The red band shows your lowest to highest goal on that weekday."))
                        }
                    }
        case .drinkTypes:
                    if !report.tintTotals.isEmpty {
                        Section("What you drank") {
                            drinkTypeChart(report.tintTotals)
                        }
                    }
        case .caffeine:
                    Section("Caffeine") {
                        perDayChart(report.points.map { ($0.day, $0.caffeineMg) }, kind: .caffeine, spot: spot,
                                    calendar: boundary.calendar, color: DrinkTint.coffee.color, unit: "mg",
                                    trend: report.caffeineTrend)
                        trendCaption(report.caffeineTrend)
                        LabeledContent("In total", value: Format.mg(report.totalCaffeineMg))
                        LabeledContent("Per day with caffeine",
                                       value: Format.mg(average(report.points.map(\.caffeineMg))))
                    }
        case .alcohol:
                    Section {
                        perDayChart(report.points.map { ($0.day, $0.standardDrinks) }, kind: .alcohol, spot: spot,
                                    calendar: boundary.calendar, color: DrinkTint.beer.color, unit: String(localized: "std. drinks"),
                                    trend: report.alcoholTrend)
                        trendCaption(report.alcoholTrend)
                        LabeledContent("Standard drinks in total", value: Format.standardDrinks(report.totalStandardDrinks))
                        LabeledContent("Days with alcohol",
                                       value: "\(report.points.filter { $0.standardDrinks > 0 }.count) of \(period.days)")
                    } header: {
                        Text("Alcohol")
                    } footer: {
                        Text("1 standard drink = 10 g of pure alcohol.")
                    }
        case .bestDay:
                    if let best = report.bestDay, let ml = best.ml {
                        Section {
                            LabeledContent("Best day", value: "\(best.day.formatted(.dateTime.weekday(.abbreviated).day().month())) · \(Format.volume(ml))")
                        }
                    }
        }
    }

    /// Edit mode: every card as one row with a show/hide button; hidden ones dimmed.
    private func editRow(_ card: StatsCard, in layout: StatsLayout) -> some View {
        let shown = layout.isVisible(card)
        return Button {
            withAnimation { editLayout?.toggle(card) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title)
                        .foregroundStyle(.primary)
                    if card == .weekly {
                        Text("Month only")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: shown ? "eye" : "eye.slash")
                    .foregroundStyle(shown ? Color.accentColor : .secondary)
            }
            .opacity(shown ? 1 : 0.45)
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityLabel(card.title)
        .accessibilityValue(shown ? Text("Shown") : Text("Hidden"))
        .accessibilityHint(shown ? Text("Hides this card") : Text("Shows this card"))
    }

    // MARK: Charts

    private func dailyChart(_ report: StatsReport, spot: StatsCompanion.Spot?, calendar: Calendar) -> some View {
        // Days with drinks and today have a goal to show; other days are "no data".
        let withGoal = report.points.filter { $0.ml != nil || $0.id == report.points.last?.id }
        let top = max(report.points.compactMap(\.ml).max() ?? 0, withGoal.map(\.goalML).max() ?? 0)
        return Chart {
            ForEach(report.points) { point in
                BarMark(x: .value("Day", point.day, unit: .day), y: .value("ml", point.ml ?? 0))
                    .foregroundStyle(point.goalReached ? Color.accentColor : Color.accentColor.opacity(0.45))
                    .cornerRadius(4)
            }
            ForEach(withGoal) { point in
                RectangleMark(x: .value("Day", point.day, unit: .day), y: .value("Goal", point.goalML), height: 2.5)
                    .foregroundStyle(Dojo.seal)
            }
        }
        .chartXAxis {
            if period == .week {
                AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) }
            } else {
                AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisValueLabel(format: .dateTime.day().month(.defaultDigits)) }
            }
        }
        .chartYScale(domain: 0...(top * 1.35))
        .volumeYAxis(top: top * 1.35)
        .chartOverlay { proxy in
            dropLayer(proxy, kind: .daily, spot: spot, calendar: calendar,
                      y: { day in report.points.first { calendar.isDate($0.day, inSameDayAs: day) }?.ml ?? 0 })
        }
        .frame(height: 200)
        .padding(.vertical, 6)
        .padding(.top, spot?.chart == .daily ? bubbleSpace : 0)
        .accessibilityLabel("Daily amounts against each day's own goal")
    }

    private func weeklyChart(_ weeks: [WeekPoint]) -> some View {
        Chart {
            ForEach(weeks) { week in
                if let range = week.goalRange {
                    // At least a thin mark: a week with one goal has no height of its own.
                    RectangleMark(x: .value("Week", week.weekStart, unit: .weekOfYear),
                                  yStart: .value("Lowest goal", range.lowerBound),
                                  yEnd: .value("Highest goal", range.upperBound), width: .ratio(0.9))
                        .foregroundStyle(Dojo.seal.opacity(0.2))
                    if range.lowerBound == range.upperBound {
                        RectangleMark(x: .value("Week", week.weekStart, unit: .weekOfYear),
                                      y: .value("Goal", range.lowerBound), width: .ratio(0.9), height: 2.5)
                            .foregroundStyle(Dojo.seal.opacity(0.5))
                    }
                }
                if let avg = week.averageML {
                    BarMark(x: .value("Week", week.weekStart, unit: .weekOfYear), y: .value("ml", avg), width: .ratio(0.5))
                        .foregroundStyle(week.goalRange.map { avg >= $0.lowerBound } == true ? Color.accentColor : Color.accentColor.opacity(0.45))
                        .cornerRadius(4)
                        .annotation(position: .top) {
                            Text("\(week.goalDays)✓").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) }
        }
        .volumeYAxis(top: weeks.flatMap { [$0.averageML ?? 0, $0.goalRange?.upperBound ?? 0] }.max() ?? 0)
        .frame(height: 180)
        .padding(.vertical, 6)
    }

    private func weekdayChart(_ points: [WeekdayPoint], spot: StatsCompanion.Spot?, calendar: Calendar) -> some View {
        let symbols = calendar.shortWeekdaySymbols
        let top = max(points.map(\.averageML).max() ?? 0, points.map(\.goalRange.upperBound).max() ?? 0, 1)
        return Chart(points) { point in
            let weekday = symbols[point.weekday - 1]
            RectangleMark(x: .value("Weekday", weekday), yStart: .value("Lowest goal", point.goalRange.lowerBound),
                          yEnd: .value("Highest goal", point.goalRange.upperBound), width: .ratio(0.9))
                .foregroundStyle(Dojo.seal.opacity(0.2))
            // At least a thin mark: one goal has no height of its own.
            if point.goalRange.lowerBound == point.goalRange.upperBound {
                RectangleMark(x: .value("Weekday", weekday), y: .value("Goal", point.goalRange.lowerBound),
                              width: .ratio(0.9), height: 2.5)
                    .foregroundStyle(Dojo.seal.opacity(0.5))
            }
            BarMark(x: .value("Weekday", weekday), y: .value("ml", point.averageML), width: .ratio(0.5))
                .foregroundStyle(Dojo.water.gradient)
                .cornerRadius(4)
        }
        .chartYScale(domain: 0...(top * 1.4))
        .volumeYAxis(top: top * 1.4)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? CGRect(origin: .zero, size: geo.size)
                Rectangle().fill(.clear).contentShape(.rect)
                    .onTapGesture { location in
                        guard let symbol = proxy.value(atX: location.x - plot.minX, as: String.self),
                              let index = symbols.firstIndex(of: symbol) else { return }
                        tapped(StatsCompanion.Pin(chart: .weekday, weekday: index + 1))
                    }
                if let spot, spot.chart == .weekday, let weekday = spot.weekday,
                   let point = points.first(where: { $0.weekday == weekday }),
                   let px = proxy.position(forX: symbols[weekday - 1]), let py = proxy.position(forY: point.averageML) {
                    dropAndBubble(spot, x: plot.minX + px, y: plot.minY + py, width: geo.size.width)
                }
            }
        }
        .frame(height: 160)
        .padding(.vertical, 6)
        .padding(.top, spot?.chart == .weekday ? bubbleSpace : 0)
    }

    /// Tapping a slice puts the drop in the middle of the donut, filled with that
    /// drink's colour and its face (coffee → hyper …), with a bubble below.
    /// Tapping the slice again or the middle hides it.
    private func drinkTypeChart(_ totals: [TintTotal]) -> some View {
        let total = totals.reduce(0) { $0 + $1.ml }
        let selected = donutTint.flatMap { tint in totals.first { $0.tint == tint } }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Chart(totals, id: \.tint) { slice in
                    SectorMark(angle: .value("ml", slice.ml), innerRadius: .ratio(0.6), angularInset: 1.5)
                        .foregroundStyle(slice.tint.ringColor)
                        .opacity(selected == nil || selected?.tint == slice.tint ? 1 : 0.35)
                        .cornerRadius(3)
                }
                .chartOverlay { _ in
                    GeometryReader { geo in
                        Color.clear.contentShape(.rect)
                            .onTapGesture { location in tappedDonut(at: location, size: geo.size, totals: totals) }
                    }
                }
                .overlay {
                    if let selected, total > 0 {
                        NinjaDrop(progress: 1, belt: Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0)),
                                  layers: [FillLayer(tint: selected.tint, fraction: selected.ml / total)],
                                  mood: CompanionLogic.mood(for: selected.tint), reaction: donutTaps, animated: false)
                            .frame(width: 30, height: 40)
                            .allowsHitTesting(false)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 120, height: 120)
                ColorLegend(totals: totals)
            }
            if let selected, total > 0 {
                SpeechBubble(text: CompanionLines.statsDrinkType(name: selected.tint.displayName, ml: selected.ml,
                                                                 share: selected.ml / total, seed: donutTaps),
                             tailEdge: .top, tailX: 60)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 6)
    }

    /// Tapping a slice selects it (the drop jumps in); the same slice, the hole
    /// or the edge hides him again. The geometry is in `StatsCompanion`.
    private func tappedDonut(at point: CGPoint, size: CGSize, totals: [TintTotal]) {
        let hit = StatsCompanion.donutSlice(at: point, in: size, totals: totals)
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) {
            if let hit, hit != donutTint {
                donutTint = hit
                donutTaps += 1
            } else {
                donutTint = nil
            }
        }
    }

    /// Small bar chart per day (caffeine, alcohol).
    private func perDayChart(_ values: [(Date, Double)], kind: StatsCompanion.Chart, spot: StatsCompanion.Spot?, calendar: Calendar,
                             color: Color, unit: String, trend: IntakeTrend) -> some View {
        let top = max(values.map(\.1).max() ?? 0, kind == .alcohol ? 1 : 50)
        return Chart {
            ForEach(values, id: \.0) { day, value in
                BarMark(x: .value("Day", day, unit: .day), y: .value(unit, value))
                    .foregroundStyle(color)
                    .cornerRadius(3)
            }
            // `.primary`: stays readable whatever colours the palette gives the bars.
            ForEach(trend.line) { point in
                LineMark(x: .value("Day", calendar.date(byAdding: .hour, value: 12, to: point.day) ?? point.day),
                         y: .value("7-day average", point.value))
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxisLabel(unit)
        .chartYScale(domain: 0...(top * 1.6))
        .chartOverlay { proxy in
            dropLayer(proxy, kind: kind, spot: spot, calendar: calendar,
                      y: { day in values.first { calendar.isDate($0.0, inSameDayAs: day) }?.1 ?? 0 })
        }
        .frame(height: 110)
        .padding(.vertical, 6)
        .padding(.top, spot?.chart == kind ? bubbleSpace : 0)
    }

    @ViewBuilder
    private func trendCaption(_ trend: IntakeTrend) -> some View {
        if let text = trend.caption(days: period.days) {
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: The drop in the charts

    /// Tap catcher plus the drop for charts with one bar per day.
    private func dropLayer(_ proxy: ChartProxy, kind: StatsCompanion.Chart, spot: StatsCompanion.Spot?, calendar: Calendar,
                           y value: @escaping (Date) -> Double) -> some View {
        GeometryReader { geo in
            let plot = proxy.plotFrame.map { geo[$0] } ?? CGRect(origin: .zero, size: geo.size)
            Rectangle().fill(.clear).contentShape(.rect)
                .onTapGesture { location in
                    guard let date = proxy.value(atX: location.x - plot.minX, as: Date.self) else { return }
                    tapped(StatsCompanion.Pin(chart: kind, day: calendar.startOfDay(for: date)))
                }
            if let spot, spot.chart == kind, let day = spot.day,
               // Bars of a day are centred on its middle.
               let px = proxy.position(forX: calendar.date(byAdding: .hour, value: 12, to: day) ?? day),
               let py = proxy.position(forY: value(day)) {
                dropAndBubble(spot, x: plot.minX + px, y: plot.minY + py, width: geo.size.width)
            }
        }
    }

    /// The drop standing on top of a bar, its bubble above the chart pointing at it.
    @ViewBuilder
    private func dropAndBubble(_ spot: StatsCompanion.Spot, x: CGFloat, y: CGFloat, width: CGFloat) -> some View {
        SpeechBubble(text: spot.text, tailEdge: .bottom, tailX: x)
            .frame(width: width, alignment: .leading)
            .frame(height: bubbleSpace - 4, alignment: .bottom)
            .offset(y: -bubbleSpace)
            .animation(.snappy(duration: 0.25), value: spot.text)
        NinjaDrop(progress: spot.progress, belt: Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0)),
                  mood: spot.mood, reaction: taps, animated: false)
            .frame(width: 26, height: 34)
            .position(x: x, y: y - 18)
            // The hop from bar to bar.
            .animation(.spring(duration: 0.4, bounce: 0.45), value: x)
            .allowsHitTesting(false)
    }

    private func tapped(_ newPin: StatsCompanion.Pin) {
        taps += 1
        pin = newPin
    }

    /// Average over days where the value isn't zero.
    private func average(_ values: [Double]) -> Double {
        let nonZero = values.filter { $0 > 0 }
        return nonZero.isEmpty ? 0 : nonZero.reduce(0, +) / Double(nonZero.count)
    }

    private func trendText(_ change: Double?) -> String {
        guard let change else { return "–" }
        return "\(change >= 0 ? "+" : "")\(Int(change.rounded())) %"
    }

    private func trendSymbol(_ change: Double?) -> String {
        guard let change else { return "chart.line.flattrend.xyaxis" }
        return change >= 0 ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis"
    }
}

private extension View {
    /// Charts plot ml. In fl oz the grid lines sit at round fl oz and are labelled in
    /// fl oz; in ml the chart keeps its own axis.
    @ViewBuilder
    func volumeYAxis(top: Double) -> some View {
        let unit = UnitStore.shared.unit
        if unit == .ml {
            self
        } else {
            chartYAxis {
                AxisMarks(values: unit.axisTicksML(top: top)) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel {
                        if let ml = value.as(Double.self) { Text(unit.displayValue(ml).formatted()) }
                    }
                }
            }
            .chartYAxisLabel(unit.symbol)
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
        case .bestDay: "Best day"
        }
    }
}
