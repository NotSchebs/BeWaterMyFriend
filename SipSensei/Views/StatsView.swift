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
    /// The first drink ever: how far ‹ goes back.
    @Query private var firstEntry: [DrinkEntry]
    @Environment(\.modelContext) private var modelContext

    /// False while another tab is shown: then nothing is drawn, so each drink
    /// logged on Today doesn't redraw every card (~100 ms per drink on the
    /// iPhone 12, 11 Nov). Coming back starts at the top.
    let isActive: Bool

    init(isActive: Bool = true) {
        self.isActive = isActive
        let cutoff = Calendar.current.date(byAdding: .day, value: -70, to: .now) ?? .now
        let cutoffKey = DayGoals.key(for: cutoff, calendar: .current)
        _dayGoals = Query(filter: #Predicate<DayGoal> { $0.dayKey >= cutoffKey })
        _entries = Query(filter: #Predicate<DrinkEntry> { $0.timestamp >= cutoff }, sort: \DrinkEntry.timestamp)
        var first = FetchDescriptor<DrinkEntry>(sortBy: [SortDescriptor(\.timestamp)])
        first.fetchLimit = 1
        _firstEntry = Query(first)
    }
    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @AppStorage(SettingsKey.weekStart) private var weekStartRaw: String?
    @State private var period = Period.week
    /// 0 = the current period, -1 the one before … (block 3, 16 Dec 2026).
    @State private var offset = 0
    @State private var showPremium = false
    /// The dates were tapped: pick any week, month or year (18 Dec 2026).
    @State private var showPicker = false
    /// The current week or month: the drop's insights only talk about these.
    private var isCurrent: Bool { offset == 0 && period != .year }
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
    /// The card with the drop (6 Nov 2026): a tapped one, else the topmost in view.
    /// One drop for the whole screen; `StatsCompanion.activeCard` decides.
    @State private var activeCard: StatsCard?
    @State private var tappedCard: StatsCard?
    /// Cards (almost) fully on screen, so his spot on the heading is visible.
    /// Changes only when one comes or goes.
    @State private var inView: Set<StatsCard> = []
    /// The chart the insight sentence is about (has room for the bubble); follows the data.
    @State private var insightChart: StatsCompanion.Chart?
    /// Taps on cards without a chart: a little gulp.
    @State private var cardTaps = 0
    /// A tap wins for a moment even if the list briefly reports the card as
    /// leaving (its layout changes when the bubble appears).
    @State private var tappedAt = Date.distantPast

    /// Room above a chart for the drop's speech bubble; grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var bubbleSpace: CGFloat = 64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    typealias Period = StatsSpan

    /// Month view: the calendar month so far instead of the last 30 days (11 Nov 2026).
    @AppStorage(SettingsKey.statsCalendarMonth) private var calendarMonth = false
    @AppStorage(SettingsKey.caffeineSpeed) private var caffeineSpeed: String?
    @AppStorage(SettingsKey.habits) private var habitsStored = ""
    /// The card data is built only when drinks, goals or settings change, not on every
    /// scroll step (that rebuilt ~35 ms of maths ~20 times per short scroll on the iPhone 12).
    private final class DataCache { var key: [AnyHashable] = []; var data: StatsCardData? }
    @State private var cache = DataCache()
    /// A card being shared as an image.
    @State private var sharing: SharedCard?
    @Environment(\.displayScale) private var displayScale

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if isActive { stats } else { Color.clear }
        }
        // Leaving the tab or the app, or sharing a card, ends editing like Done.
        // Leaving also goes back to the current period (user, 18 Dec 2026).
        .onChange(of: isActive) { finishEditing(); offset = 0 }
        .onChange(of: scenePhase) { _, phase in if phase == .background { finishEditing(); offset = 0 } }
        .onChange(of: sharing != nil) { _, open in if open { finishEditing() } }
    }

    private var stats: some View {
        NavigationStack {
            let boundary = DayBoundary(dayEndMinutes: dayEndMinutes, calendar: WeekStart.calendar(raw: weekStartRaw))
            let today = boundary.logicalDay(for: .now)
            let goals = DayGoals.make(rows: dayGoals, todayGoal: goalML, today: today, calendar: boundary.calendar)
            let data = cachedData(boundary: boundary, today: today, goals: goals)
            let chart = activeCard.flatMap { data.hasContent($0) ? $0.dropChart : nil }
            // Computed here once per update, so the room for his bubble stays put.
            let currentInsight = editLayout == nil && isCurrent
                ? StatsCompanion.insightChart(report: data.report, entries: entries, calendar: boundary.calendar, today: today)
                : nil
            let spot = editLayout == nil && isCurrent
                ? chart.flatMap { StatsCompanion.cardSpot(chart: $0, pin: pin, report: data.report, weekdays: data.weekdays,
                                                          entries: entries, calendar: boundary.calendar,
                                                          today: today, taps: taps) }
                : nil
            // No drinks yet: only the message. Drawn over the cards it covered their titles (13 Nov).
            Group { if firstEntry.isEmpty && editLayout == nil {
                ContentUnavailableView("No stats yet", systemImage: "chart.bar",
                                       description: Text("Log drinks for a few days to see your trends."))
            } else {
            List {
                Section {
                    VStack(spacing: 8) {
                        Picker("Period", selection: periodChoice) {
                            ForEach(Period.allCases) { Text($0 == .week ? "Week" : $0 == .month ? "Month" : "Year").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        let firstDay = firstEntry.first.map { boundary.logicalDay(for: $0.timestamp) }
                        let earliest = StatsPeriods.earliestOffset(period, firstDay: firstDay, today: today, calendar: boundary.calendar)
                        HStack {
                            Button("Earlier", systemImage: "chevron.left") {
                                if PremiumAccess.isUnlocked(.stats) { offset -= 1 } else { showPremium = true }
                            }
                            .disabled(offset <= earliest)
                            // The name is the section header below; here the dates. Tapping them opens the picker.
                            Button {
                                if PremiumAccess.isUnlocked(.stats) { showPicker = true } else { showPremium = true }
                            } label: {
                                Text(data.periodDays.first.flatMap { first in data.periodDays.last.map { (first..<$0) } }?
                                    .formatted(.interval.day().month(.abbreviated).year()) ?? "")
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.primary)
                                    .frame(maxWidth: .infinity)
                            }
                            .labelStyle(.titleOnly)
                            .accessibilityHint("Pick a period")
                            .accessibilityIdentifier("statsPeriodDates")
                            .sheet(isPresented: $showPicker) {
                                NavigationStack {
                                    StatsPeriodPicker(span: period, first: firstDay ?? today, today: today,
                                                      shown: data.periodDays.last ?? today, calendar: boundary.calendar) { day in
                                        offset = max(StatsPeriods.offset(period, containing: day, today: today,
                                                                         calendar: boundary.calendar), earliest)
                                        showPicker = false
                                    }
                                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPicker = false } } }
                                }
                                .presentationDetents([.medium, .large])
                            }
                            Button("Later", systemImage: "chevron.right") { offset += 1 }
                                .disabled(offset >= 0)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .padding(.horizontal, 8)
                        if offset != 0 {
                            Button("Back to now", systemImage: "arrow.uturn.forward") { offset = 0 }
                                .font(.footnote.weight(.semibold))
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .tint(Dojo.ink)
                                .accessibilityIdentifier("statsBackToNow")
                        }
                        if period == .month && offset == 0 {
                            Picker("Month", selection: $calendarMonth) {
                                Text("Last 30 days").tag(false)
                                Text(today.formatted(.dateTime.month(.wide))).tag(true)
                            }
                            .pickerStyle(.segmented)
                            .controlSize(.small)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    StatTileRow {
                        StatTile(title: "Avg / day", value: data.report.averageML.map { Format.volume($0) } ?? "–", symbol: "drop.fill")
                        let change = StatsExtras.changePercent(now: data.report.averageML ?? 0, before: data.previous.averageML)
                        StatTile(title: "Goal days", value: "\(data.report.goalDays)/\(data.days)", symbol: "checkmark.seal.fill")
                        StatTile(title: "Trend", value: trendText(data.report.averageML == nil ? nil : change),
                                 symbol: trendSymbol(data.report.averageML == nil ? nil : change))
                    }
                    .padding(.vertical, 4)
                } header: {
                    InfoHeader(LocalizedStringKey(data.nowName),
                               info: "Trend compares the average with \(data.previousName). Days without entries are left out, not counted as zero.")
                }

                if let editLayout {
                    Section {
                        ForEach(editLayout.visible, id: \.self) { card in
                            editCard(card, data: data, spot: spot)
                        }
                        .onMove { from, to in self.editLayout?.move(fromOffsets: from, toOffset: to) }
                    } header: {
                        Text("Drag to reorder, − to hide")
                    }
                    Section {
                        AddCardsTray(cards: editLayout.addable) { card in
                            withAnimation { self.editLayout?.show(card) }
                        }
                    } header: {
                        Text("Add cards")
                    } footer: {
                        Text("🔒 = Premium.")
                    }
                } else {
                    // "Caffeine today" is about now: not shown for other periods.
                    ForEach(layout.visible.filter { isCurrent || ($0 != .caffeineLeft && $0 != .challenges) }) { card in
                        Group {
                            Section {
                                cardWithDrop(card, data: data, spot: spot)
                                    .onScrollVisibilityChange(threshold: 0.9) { visible in
                                        if visible { inView.insert(card) } else { inView.remove(card) }
                                        updateActiveCard()
                                    }
                                    .contextMenu {
                                        Button("Edit cards", systemImage: "slider.horizontal.3") { toggleEditing() }
                                        Button("Share as image", systemImage: "square.and.arrow.up") { share(card, data: data) }
                                    }
                            } header: {
                                cardHeader(card, data: data)
                            }
                        }
                    }
                }

                Section {
                    Button(editLayout == nil ? "Customise" : "Done", systemImage: editLayout == nil ? "slider.horizontal.3" : "checkmark") {
                        toggleEditing()
                    }
                    .fontWeight(editLayout == nil ? .regular : .semibold)
                    .accessibilityIdentifier("statsEditCards")
                }
            }
            } }
            .environment(\.editMode, .constant(editLayout == nil ? .inactive : .active))
            .onChange(of: currentInsight, initial: true) { _, chart in insightChart = chart }
            .dojoBackground()
            .navigationTitle("Stats")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editLayout == nil ? "Edit" : "Done") { toggleEditing() }
                        .fontWeight(editLayout == nil ? .regular : .semibold)
                }
            }
            // Arrived from Settings › Stats › "Cards on the Stats screen".
            .onAppear {
                guard AppRouter.shared.editStatsCards else { return }
                AppRouter.shared.editStatsCards = false
                withAnimation { editLayout = layout }
            }
            .onChange(of: "\(period.rawValue) \(calendarMonth) \(offset)") {
                finishEditing()
                pin = nil
                donutTint = nil
            }
            .sheet(item: $sharing) { shared in
                SharedCardSheet(shared: shared)
            }
            .sheet(isPresented: $showPremium) {
                NavigationStack {
                    PremiumPage()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPremium = false } } }
                }
            }
        }
    }

    // MARK: Cards

    /// Week · Month · Year. Year is Premium; a new period starts at the current one.
    private var periodChoice: Binding<Period> {
        Binding(get: { period }, set: { new in
            if new == .year && !PremiumAccess.isUnlocked(.stats) { showPremium = true } else { period = new; offset = 0 }
        })
    }

    /// Browsing back: the drinks and goals of that time (the queries only hold the last 10 weeks),
    /// from 8 weeks before the last day shown, for the habit and money trends.
    /// shortcut: cached with the rest of the card data, so editing an old drink in History shows here
    /// only after switching periods; add a change counter to the cache key if that matters.
    private func olderData(_ window: StatsWindow, boundary: DayBoundary, today: Date) -> ([DrinkEntry], DayGoals) {
        let calendar = boundary.calendar
        let eightWeeks = calendar.date(byAdding: .day, value: -56, to: window.lastDay) ?? window.lastDay
        let first = min(window.before.first ?? eightWeeks, eightWeeks)
        let start = boundary.interval(forLogicalDay: first).start
        let end = boundary.interval(forLogicalDay: window.lastDay).end
        let entries = (try? modelContext.fetch(FetchDescriptor<DrinkEntry>(
            predicate: #Predicate { $0.timestamp >= start && $0.timestamp < end }, sortBy: [SortDescriptor(\.timestamp)]))) ?? []
        let fromKey = DayGoals.key(for: first, calendar: calendar)
        let rows = (try? modelContext.fetch(FetchDescriptor<DayGoal>(predicate: #Predicate { $0.dayKey >= fromKey }))) ?? []
        return (entries, DayGoals.make(rows: rows, todayGoal: goalML, today: today, calendar: calendar))
    }

    /// The year view draws one bar per month.
    private func chartPoints(_ data: StatsCardData) -> [DayPoint] {
        period == .year ? StatsPeriods.monthly(data.report.points, calendar: data.calendar) : data.report.points
    }
    private var barUnit: Calendar.Component { period == .year ? .month : .day }

    /// Reuses the last card data while nothing it depends on changed.
    /// shortcut: drinks are compared by count, newest time and last edit; an edit that
    /// changes none of these (impossible from the editor, which sets modifiedAt) would be missed.
    private func cachedData(boundary: DayBoundary, today: Date, goals: DayGoals) -> StatsCardData {
        let key: [AnyHashable] = [entries.count, entries.last?.timestamp, entries.compactMap(\.modifiedAt).max(),
                                  dayGoals.map { [$0.goalML, $0.workoutMinutes, $0.maxTempC] }, calendarMonth, period, offset, goalML, dayEndMinutes,
                                  weekStartRaw, today, UnitStore.shared.unit.rawValue, habitsStored]
        if key == cache.key, let data = cache.data { return data }
        let data = cardData(boundary: boundary, today: today, goals: goals)
        cache.key = key
        cache.data = data
        return data
    }

    private func cardData(boundary: DayBoundary, today: Date, goals: DayGoals) -> StatsCardData {
        let calendar = boundary.calendar
        let window = StatsPeriods.window(period, offset: offset, calendarMonth: calendarMonth, today: today, calendar: calendar)
        let (days, before, last) = (window.days, window.before, window.lastDay)
        let (entries, goals) = isCurrent ? (self.entries, goals) : olderData(window, boundary: boundary, today: today)
        let report = StatsCalculator.report(entries: entries, days: days.count, goals: goals, today: last, boundary: boundary)
        let previous = StatsCalculator.report(entries: entries, days: before.count, goals: goals,
                                              today: before.last ?? today, boundary: boundary)
        let allSummaries = Summaries.daily(entries: entries, boundary: boundary)
        let inDays = { (set: Set<Date>) in entries.filter { set.contains(boundary.logicalDay(for: $0.timestamp)) } }
        let factors = Dictionary(dayGoals.map {
            ($0.dayKey, StatsExtras.DayFactors(goalML: $0.goalML, workoutMinutes: $0.workoutMinutes, workoutML: $0.workoutML,
                                              maxTempC: $0.maxTempC, heatML: $0.heatML, coldML: $0.coldML))
        }, uniquingKeysWith: { a, _ in a })
        let first = days.first ?? today
        let (nowName, previousName): (String, String) = switch (period, offset) {
        case (.week, 0): (String(localized: "This week"), String(localized: "the week before"))
        case (.week, -1): (String(localized: "Last week"), String(localized: "the week before"))
        case (.week, _): (String(localized: "Week of \(first.formatted(.dateTime.day().month()))"), String(localized: "the week before"))
        case (.month, 0) where calendarMonth: (String(localized: "\(today.formatted(.dateTime.month(.wide))) so far"),
                                              String(localized: "the same days last month"))
        case (.month, 0): (String(localized: "These 30 days"), String(localized: "the 30 days before"))
        case (.month, _): (first.formatted(.dateTime.month(.wide).year()), String(localized: "the month before"))
        case (.year, 0): (String(localized: "\(first.formatted(.dateTime.year())) so far"), String(localized: "the same days last year"))
        case (.year, _): (first.formatted(.dateTime.year()), String(localized: "the year before"))
        }
        var data = StatsCardData(
            report: report, previous: previous,
            weekdays: StatsCalculator.weekdays(report.points, calendar: calendar),
            entries: inDays(Set(days)), previousEntries: inDays(Set(before)), allEntries: entries,
            summaries: allSummaries.filter { Set(days).contains($0.day) },
            previousSummaries: allSummaries.filter { Set(before).contains($0.day) },
            factors: factors, goals: goals, boundary: boundary, today: last,
            periodDays: days, previousDays: before, nowName: nowName, previousName: previousName, isWeek: period == .week,
            habitRules: HabitRules(stored: habitsStored), habitResults: [:], habitTrend: [],
            moneyNow: Money.Spend(), moneyBefore: Money.Spend(), moneyTrend: [])
        data.isYear = period == .year
        data.computeHabitsAndMoney()
        return data
    }

    private func toggleEditing() {
        if editLayout != nil { finishEditing() } else { withAnimation { editLayout = layout } }
    }

    /// Done: saves the edited layout once. Does nothing outside edit mode.
    private func finishEditing() {
        guard let editLayout else { return }
        withAnimation {
            cardsStored = editLayout.stored
            self.editLayout = nil
            pin = nil
            donutTint = nil
        }
    }

    /// The heading, with the drop's pose standing on the card's top edge at the
    /// right when this card has him and he isn't on a bar or in the donut. An
    /// overlay, so nothing moves when he comes or goes.
    private func cardHeader(_ card: StatsCard, data: StatsCardData) -> some View {
        let hasContent = data.hasContent(card)
        let showsPose = activeCard == card
            && (!hasContent || (card.dropChart == nil && !(card == .drinkTypes && donutTint != nil)))
        return cardTitle(card)
            // Always the same room on the right, so a long title (large text) never
            // runs under him and nothing moves when he comes or goes.
            .padding(.trailing, 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottomTrailing) {
                if showsPose {
                    StatsCardDrop(pose: StatsCompanion.pose(for: card, hasContent: hasContent),
                                  belt: Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0)),
                                  progress: 0.7,
                                  reaction: reduceMotion ? 0 : cardTaps)
                        .offset(y: 8)
                        .allowsHitTesting(false)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
                }
            }
    }

    @ViewBuilder
    private func cardTitle(_ card: StatsCard) -> some View {
        switch card {
        case .weekday: StatsCardTitle(card: card, info: period == .week ? "The red mark is that day's own goal."
                                                             : "The red band shows your lowest to highest goal on that weekday.")
        default: StatsCardTitle(card: card, info: StatsCardViews.info(card, halfLifeHours: Int(CaffeineSpeed.stored(caffeineSpeed).halfLifeHours)))
        }
    }

    /// One card's contents as a single row, so edit mode can drag it as one piece.
    @ViewBuilder
    private func cardContent(_ card: StatsCard, data: StatsCardData, spot: StatsCompanion.Spot?) -> some View {
        let calendar = data.calendar
        Group {
            switch card {
            case .daily:
                dailyChart(data, spot: spot, calendar: calendar)
            case .weekday:
                VStack(alignment: .leading, spacing: 8) {
                    weekdayChart(data.weekdays, spot: spot, calendar: calendar)
                    let split = StatsExtras.weekendSplit(points: data.report.points, calendar: calendar)
                    if let weekday = split.weekday, let weekend = split.weekend,
                       let change = StatsExtras.changePercent(now: weekend, before: weekday) {
                        Text(change >= 0 ? "Weekends: \(Int(change.rounded())) % more than weekdays"
                                         : "Weekends: \(Int((-change).rounded())) % less than weekdays")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            case .drinkTypes:
                VStack(alignment: .leading, spacing: 8) {
                    drinkTypeChart(data.report.tintTotals)
                    if let share = StatsExtras.waterShare(entries: data.entries) {
                        StackedValue("Plain or sparkling water", value: Format.percent(share))
                    }
                    if let count = StatsExtras.drinkCount(entries: data.entries, loggedDays: data.report.loggedDays) {
                        StackedValue("Drinks per day · typical glass",
                                     value: "\(count.perDay.formatted(.number.precision(.fractionLength(0...1)))) · \(Format.volume(count.typicalML))")
                    }
                }
            case .caffeine:
                VStack(alignment: .leading, spacing: 8) {
                    perDayChart(chartPoints(data).map { ($0.day, $0.caffeineMg) }, kind: .caffeine, spot: spot,
                                calendar: calendar, color: DrinkTint.coffee.color, unit: "mg", trend: data.report.caffeineTrend,
                                reference: 400, data: data)
                    if let change = StatsCardViews.change(StatsExtras.changePercent(now: data.report.totalCaffeineMg,
                                                                                    before: data.previous.totalCaffeineMg)) {
                        StackedValue("Compared with \(data.previousName)", value: change)
                    }
                    StackedValue("Per day with caffeine", value: Format.mg(average(data.report.points.map(\.caffeineMg))))
                    if let last = StatsExtras.lastCaffeine(entries: data.entries, boundary: data.boundary) {
                        StackedValue("Last caffeine, usually", value: StatsCardViews.clock(last, on: data.today))
                    }
                    CaffeinePageLink(boundary: data.boundary)
                }
            case .alcohol:
                VStack(alignment: .leading, spacing: 8) {
                    perDayChart(chartPoints(data).map { ($0.day, $0.standardDrinks) }, kind: .alcohol, spot: spot,
                                calendar: calendar, color: DrinkTint.beer.color, unit: String(localized: "std. drinks"),
                                trend: data.report.alcoholTrend, data: data)
                    trendCaption(data.report.alcoholTrend, days: data.days)
                    StackedValue("Standard drinks in total", value: Format.standardDrinks(data.report.totalStandardDrinks))
                    StackedValue("Alcohol-free days",
                                 value: String(localized: "\(data.loggedPoints.filter { $0.standardDrinks == 0 }.count) of \(data.loggedPoints.count) logged"))
                    StackedValue("Longest alcohol-free run",
                                 value: String(localized: "\(StatsExtras.alcoholFree(points: data.report.points).best) days"))
                    AlcoholWeekLine(entries: data.allEntries, boundary: data.boundary, today: data.today)
                    AlcoholPageLink(boundary: data.boundary)
                }
            default:
                StatsCardViews.content(card, data: data)
            }
        }
        .premiumPreview(card.isPremium)
    }

    /// Edit mode: the real card, jiggling, with − to hide; the list's own handle drags it.
    private func editCard(_ card: StatsCard, data: StatsCardData, spot: StatsCompanion.Spot?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    withAnimation { editLayout?.hide(card) }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .red)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("Hide \(Text(card.title))"))
                HStack(spacing: 6) {
                    Text(card.title).font(.headline)
                    if card.isPremium { PremiumLock() }
                }
            }
            Group {
                if data.hasContent(card) {
                    cardContent(card, data: data, spot: nil)
                } else {
                    Text("Not enough data yet")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .scaleEffect(0.96)
    }

    private func share(_ card: StatsCard, data: StatsCardData) {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(card.title).font(.headline)
                Spacer()
                Text("SipSensei").font(.caption.bold()).foregroundStyle(.secondary)
            }
            cardContent(card, data: data, spot: nil)
        }
        .padding(20)
        .frame(width: 360)
        .background(Color(.systemBackground))
        let renderer = ImageRenderer(content: content)
        renderer.scale = displayScale
        if let image = renderer.uiImage { sharing = SharedCard(image: image, title: card.title) }
    }

    // MARK: Charts

    private func dailyChart(_ data: StatsCardData, spot: StatsCompanion.Spot?, calendar: Calendar) -> some View {
        let report = data.report
        // Month view: the 7-day average (the same tested maths as caffeine and alcohol).
        let summaries = Dictionary((data.summaries + data.previousSummaries).map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        let trend = period == .month
            ? StatsCalculator.intakeTrend(days: data.periodDays, previous: data.previousDays, summaries: summaries, value: \.goalFluidML)
            : IntakeTrend()
        // Days with drinks and today have a goal to show; other days are "no data".
        let points = chartPoints(data)
        let withGoal = points.filter { $0.ml != nil || $0.id == points.last?.id }
        let top = max(points.compactMap(\.ml).max() ?? 0, withGoal.map(\.goalML).max() ?? 0)
        return Chart {
            ForEach(points) { point in
                BarMark(x: .value("Day", point.day, unit: barUnit), y: .value("ml", point.ml ?? 0))
                    .foregroundStyle(point.goalReached ? Color.accentColor : Color.accentColor.opacity(0.45))
                    .cornerRadius(4)
            }
            ForEach(withGoal) { point in
                RectangleMark(x: .value("Day", point.day, unit: barUnit), y: .value("Goal", point.goalML), height: 2.5)
                    .foregroundStyle(Dojo.seal)
            }
            ForEach(trend.line) { point in
                LineMark(x: .value("Day", calendar.date(byAdding: .hour, value: 12, to: point.day) ?? point.day),
                         y: .value("7-day average", point.value))
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .chartXAxis {
            if data.isWeek {
                AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) }
            } else if data.isYear {
                AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.narrow)) }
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
        .padding(.top, hasBubble(.daily, spot: spot) ? bubbleSpace : 0)
        .accessibilityLabel("Daily amounts against each day's own goal")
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
        .padding(.top, hasBubble(.weekday, spot: spot) ? bubbleSpace : 0)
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
                tappedCard = .drinkTypes
                activeCard = .drinkTypes
            } else {
                donutTint = nil
            }
        }
    }

    /// Small bar chart per day (caffeine, alcohol).
    private func perDayChart(_ values: [(Date, Double)], kind: StatsCompanion.Chart, spot: StatsCompanion.Spot?, calendar: Calendar,
                             color: Color, unit: String, trend: IntakeTrend, reference: Double? = nil,
                             data: StatsCardData) -> some View {
        // With a reference line (400 mg caffeine) the scale always shows it.
        let top = max(values.map(\.1).max() ?? 0, kind == .alcohol ? 1 : 50, (reference ?? 0) / 1.5)
        return Chart {
            ForEach(values, id: \.0) { day, value in
                BarMark(x: .value("Day", day, unit: barUnit), y: .value(unit, value))
                    .foregroundStyle(color)
                    .cornerRadius(3)
            }
            // `.primary`: stays readable whatever colours the palette gives the bars.
            // Not in the year view: a daily line over monthly bars.
            ForEach(period == .year ? [] : trend.line) { point in
                LineMark(x: .value("Day", calendar.date(byAdding: .hour, value: 12, to: point.day) ?? point.day),
                         y: .value("7-day average", point.value))
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let reference {
                RuleMark(y: .value("Reference", reference))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("\(Int(reference)) \(unit)").font(.caption2).foregroundStyle(.secondary)
                    }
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
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)  // axis labels in a fixed-height chart
        .padding(.vertical, 6)
        .padding(.top, hasBubble(kind, spot: spot) ? bubbleSpace : 0)
    }

    @ViewBuilder
    private func trendCaption(_ trend: IntakeTrend, days: Int) -> some View {
        if let text = trend.caption(days: days) {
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
        // He only talks after a tap: a bubble needs room above the chart, and making
        // room while scrolling would shift the list under the finger.
        if pin != nil || spot.chart == insightChart {
            SpeechBubble(text: spot.text, tailEdge: .bottom, tailX: x)
                .frame(width: width, alignment: .leading)
                .frame(height: bubbleSpace - 4, alignment: .bottom)
                .offset(y: -bubbleSpace)
                .animation(.snappy(duration: 0.25), value: spot.text)
        }
        NinjaDrop(progress: spot.progress, belt: Belt.belt(forGoalDays: max(bestGoalDays - prestigeBase, 0)),
                  mood: spot.mood, reaction: reduceMotion ? 0 : taps, animated: false,
                  face: spot.chart == .alcohol ? .worried : .auto)
            .frame(width: 26, height: 34)
            .position(x: x, y: y - 18)
            // The hop from bar to bar; with Reduce Motion he's simply there.
            .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.45), value: x)
            .allowsHitTesting(false)
    }

    private func tapped(_ newPin: StatsCompanion.Pin) {
        taps += 1
        pin = newPin
        if let card = StatsCard.allCases.first(where: { $0.dropChart == newPin.chart }) { select(card) }
    }

    // MARK: One drop, many cards

    /// Room for the bubble above a chart: after a tap on it, and always on the
    /// insight's chart (so scrolling never shifts the list).
    private func hasBubble(_ chart: StatsCompanion.Chart, spot: StatsCompanion.Spot?) -> Bool {
        (spot?.chart == chart && pin != nil) || insightChart == chart
    }

    /// A card tapped anywhere: the drop goes there (and stays while it's in view).
    private func select(_ card: StatsCard) {
        // A tapped card is on screen, even if the list hasn't said so yet.
        inView.insert(card)
        tappedCard = card
        tappedAt = .now
        updateActiveCard()
    }

    private func updateActiveCard() {
        var onScreen = layout.visible.filter { inView.contains($0) }
        if let tappedCard, Date.now.timeIntervalSince(tappedAt) < 1, !onScreen.contains(tappedCard) {
            onScreen.insert(tappedCard, at: 0)
        }
        let next = StatsCompanion.activeCard(current: activeCard, inView: onScreen, tapped: tappedCard)
        if tappedCard != nil, tappedCard != next { tappedCard = nil }
        guard next != activeCard else { return }
        // A hop between cards; with Reduce Motion he just changes pose in place.
        withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.35)) {
            if next != .drinkTypes { donutTint = nil }
            if next?.dropChart != pin?.chart { pin = nil }
            activeCard = next
        }
    }

    /// The card's contents with the drop: on a bar (charts), in the donut, or in a
    /// pose at the card's top corner. Empty cards say so, and he sleeps on them.
    @ViewBuilder
    private func cardWithDrop(_ card: StatsCard, data: StatsCardData, spot: StatsCompanion.Spot?) -> some View {
        let hasContent = data.hasContent(card)
        Group {
            if hasContent {
                cardContent(card, data: data, spot: spot)
            } else {
                Text("Not enough data yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .contentShape(.rect)
        .simultaneousGesture(TapGesture().onEnded {
            // Bar charts and the donut handle their own taps (and select the card).
            guard card.dropChart == nil || !hasContent else { return }
            cardTaps += 1
            select(card)
        })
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
