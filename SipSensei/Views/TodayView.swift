import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var context
    /// Only recent drinks (performance): older days live in the stored `DojoArchive`.
    @Query private var entries: [DrinkEntry]
    @Query private var dayGoals: [DayGoal]
    @Query(sort: [SortDescriptor(\DrinkPreset.sortOrder), SortDescriptor(\DrinkPreset.name)])
    private var presets: [DrinkPreset]
    @AppStorage(SettingsKey.dojoArchive) private var archiveData = Data()
    @AppStorage(SettingsKey.dojoBestStreak) private var bestStreak = 0
    @Environment(\.todayBackground) private var todayBackground

    init() {
        // A bit more than the live days, so a gap before the archive catches up is covered.
        let cutoff = Calendar.current.date(byAdding: .day, value: -(DojoArchive.liveDays + 3), to: .now) ?? .now
        let cutoffKey = DayGoals.key(for: cutoff, calendar: .current)
        _dayGoals = Query(filter: #Predicate<DayGoal> { $0.dayKey >= cutoffKey })
        _entries = Query(filter: #Predicate<DrinkEntry> { $0.timestamp >= cutoff },
                         sort: \DrinkEntry.timestamp, order: .reverse)
    }

    private var archive: DojoArchive {
        (try? JSONDecoder().decode(DojoArchive.self, from: archiveData)) ?? DojoArchive()
    }

    @AppStorage(SettingsKey.dailyGoalML) private var goalML = SettingsDefault.dailyGoalML
    @AppStorage(SettingsKey.dayEndMinutes) private var dayEndMinutes = SettingsDefault.dayEndMinutes
    @AppStorage(SettingsKey.paceNotes) private var paceNotes = true
    @AppStorage(SettingsKey.challenges) private var challengesStored = ""
    @AppStorage(SettingsKey.habits) private var habitsStored = ""

    /// Highest goal-day count ever reached; belts are based on it so they're never lost.
    @AppStorage(SettingsKey.dojoBestGoalDays) private var bestGoalDays = 0
    @AppStorage(SettingsKey.dojoBelt) private var awardedBeltRaw = 0
    @AppStorage(SettingsKey.prestigeLevel) private var prestigeLevel = 0
    @AppStorage(SettingsKey.prestigeBaseGoalDays) private var prestigeBase = 0

    @State private var editor: EditorMode?
    @State private var showScanner = false
    @State private var showAddDrink = false
    @State private var showAlcoholInfo = false
    @State private var flashedPreset: PersistentIdentifier?
    @State private var showAddToQuickLog = false
    @State private var showPresets = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var router = AppRouter.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var loggedCount = 0
    @State private var showDojo = false
    @State private var earnedBelt: Belt?
    @State private var splashTrigger = 0
    /// The drop gulps once for every new drink today.
    @State private var reactionCount = 0

    var body: some View {
        NavigationStack {
            // Re-evaluate every minute so "today" rolls over at the day end.
            TimelineView(.everyMinute) { timeline in
                content(now: timeline.date)
            }
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add drink", systemImage: "plus") { showAddDrink = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Scan", systemImage: "barcode.viewfinder") { showScanner = true }
                }
            }
            .sheet(item: $editor) { mode in
                DrinkEditorView(mode: mode)
            }
            .sheet(isPresented: $showAddDrink) {
                AddDrinkView(
                    onPick: { draft in present { editor = .prefilled(draft) } },
                    onNew: { present { editor = .newEntry } },
                    onScan: { present { showScanner = true } }
                )
            }
            .sheet(isPresented: $showScanner) {
                ScanView { draft in
                    // Open the review once the scanner sheet has gone.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(400))
                        editor = .scanned(draft)
                    }
                }
            }
            .sheet(isPresented: $showAddToQuickLog) {
                AddToQuickLogView(presets: presets) { draft in addToQuickLog(draft) }
            }
            .sheet(isPresented: $showPresets) {
                NavigationStack {
                    PresetListView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { showPresets = false }
                            }
                        }
                }
            }
            .fullScreenCover(item: $earnedBelt) { belt in
                BeltEarnedView(belt: belt)
            }
            .haptic(.success, trigger: loggedCount)
            // Opening any sheet ends Quick log editing, like Done.
            .onChange(of: editor != nil || showScanner || showAddDrink || showAddToQuickLog || showPresets || showDojo) { _, open in
                if open { router.editingQuickLog = false }
            }
            // Opened from a reminder's "New drink" or "Scan" button (or a link).
            .onChange(of: router.pendingAction, initial: true) { handlePendingAction() }
            .onChange(of: scenePhase) { handlePendingAction() }
            .onAppear { if AppEnvironment.showsBlackBeltForTest { earnedBelt = .black } }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let boundary = DayBoundary(dayEndMinutes: dayEndMinutes)
        let today = boundary.logicalDay(for: now)
        let interval = boundary.interval(forLogicalDay: today)
        let todaysEntries = entries.filter { interval.contains($0.timestamp) && $0.timestamp < interval.end }
        let summary = Summaries.summary(forLogicalDay: today, entries: todaysEntries, boundary: boundary)
        let progress = summary.progress(goalML: goalML)
        let stats = DojoProgress.stats(recentDays: Summaries.daily(entries: entries, boundary: boundary),
                                       archive: archive, goals: DayGoals.make(rows: dayGoals, todayGoal: goalML, today: today, calendar: boundary.calendar),
                                       today: today, calendar: boundary.calendar)
        let goalDays = DojoProgress.rankGoalDays(bestTotal: bestGoalDays, currentTotal: stats.goalDays,
                                                 prestigeBase: prestigeBase)
        let belt = Belt.belt(forGoalDays: goalDays)
        let layers = CompanionLogic.fillLayers(entries: todaysEntries, goalML: goalML)
        let legend = CompanionLogic.tintTotals(entries: todaysEntries)
        // The timeline's date is the start of the minute; a drink logged a few
        // seconds later must already count, so use the exact time here.
        let moodState = CompanionLogic.moodState(entries: entries, now: max(now, .now))
        let mood = moodState.mood
        let paceNote = paceNotes ? HydrationPace.note(drinks: todaysEntries.map { ($0.timestamp, $0.hydrationML) },
                                                      todayML: summary.goalFluidML, goalML: goalML,
                                                      hadWorkout: hadWorkoutToday, now: max(now, .now)) : nil

        ScrollViewReader { scroller in
        List {
            Section {
                progressHeader(summary: summary, progress: progress, layers: layers, legend: legend) {
                    withAnimation { scroller.scrollTo(Self.drinksAnchor, anchor: .top) }
                }
                .overlay { SplashBurst(trigger: splashTrigger) }
                CompanionView(progress: progress, layers: layers, mood: mood,
                              reason: moodState.reason, until: moodState.until,
                              note: paceNote.map(HydrationPace.text(for:)), reaction: reactionCount, belt: belt,
                              prestige: prestigeLevel, stats: stats,
                              goalDaysTowardBelt: goalDays) { showDojo = true }
                if let line = challengeLine(today: today, boundary: boundary) {
                    ChallengeTodayLine(text: line)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("todayChallengeLine")
                }
            }
            .listRowBackground(
                ZStack {
                    Dojo.card
                    TodayBackgroundView(background: todayBackground)
                }
            )

            Section {
                QuickLogGrid(presets: sortedPresets, flashed: flashedPreset, isEditing: Bindable(router).editingQuickLog,
                             onTap: { log($0) },
                             onReorder: { order in
                                 QuickLogRules.reorder(order, in: presets)
                                 try? context.save()
                             },
                             onRemove: { preset in
                                 // Only leaves the grid: still in search and remembered for its barcode.
                                 withAnimation(.spring(duration: 0.3)) { preset.isInQuickLog = false }
                                 try? context.save()
                             },
                             onAdd: { showAddToQuickLog = true })
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                .id(Self.quickLogAnchor)
                if router.editingQuickLog {
                    Button("All drink presets", systemImage: "list.bullet") { showPresets = true }
                }
            } header: {
                InfoHeader("Quick log", info: "Tap a drink to log it now. Long-press to rearrange or manage your drinks.")
            } footer: {
                if router.editingQuickLog {
                    Text(QuickLogRules.isFull(presets)
                         ? "Drag a drink above the line to put it on your widgets. – removes. The Quick log is full (\(QuickLogRules.maxItems)): remove one to add another."
                         : "Drag a drink above the line to put it on your widgets. – removes, + adds.")
                }
            }

            Section("Today's drinks") {
                if todaysEntries.isEmpty {
                    Text("Nothing logged yet.")
                        .foregroundStyle(.secondary)
                        .id(Self.drinksAnchor)
                } else {
                    ForEach(todaysEntries) { entry in
                        Button {
                            editor = .editEntry(entry)
                        } label: {
                            EntryRow(entry: entry)
                        }
                        .tint(.primary)
                        .id(entry.id == todaysEntries.first?.id ? AnyHashable(Self.drinksAnchor) : AnyHashable(entry.id))
                    }
                    .onDelete { offsets in
                        EntryActions.delete(offsets.map { todaysEntries[$0] }, in: context)
                    }
                }
            }
        }
        // In edit mode a drag moves tiles, never the page. With very large text the
        // grid may not fit on the screen, so scrolling stays on there.
        .scrollDisabled(router.editingQuickLog && (!typeSize.isAccessibilitySize || router.holdingQuickLogTile))
        // Room to bring the Quick log right under Done, however short the list below it is.
        .contentMargins(.bottom, router.editingQuickLog ? 400 : 0, for: .scrollContent)
        .onChange(of: router.editingQuickLog) { _, editing in
            guard editing else { return }
            // One smooth move, leaving room for the floating Done.
            withAnimation(.smooth(duration: 0.35)) {
                // Done is bigger with very large text: stay below it, not under it.
                scroller.scrollTo(Self.quickLogAnchor,
                                  anchor: UnitPoint(x: 0.5, y: typeSize.isAccessibilitySize ? 0.2 : 0.13))
            }
        }
        }
        .dojoBackground()
        .sheet(isPresented: $showDojo) {
            DojoView(progress: progress, layers: layers, mood: mood, belt: belt, stats: stats,
                     goalDays: goalDays, prestige: prestigeLevel) {
                startPrestige(totalGoalDays: max(bestGoalDays, stats.goalDays))
            }
        }
        .onChange(of: stats.goalDays, initial: true) { _, newValue in
            updateRank(goalDays: newValue)
        }
        // Zodiac backgrounds unlock by best streak; remembered, so a broken streak keeps them.
        .onChange(of: stats.bestStreak, initial: true) { _, best in
            if best > bestStreak { bestStreak = best }
        }
        // Once a day (and on first launch), move finished days into the archive.
        // Also when the archive was cleared to be counted again.
        .task(id: [today.timeIntervalSince1970, archiveData.isEmpty ? 0 : 1]) { advanceArchive(today: today, boundary: boundary) }
        .onChange(of: todaysEntries.count) { old, new in
            if new > old { reactionCount += 1 }
        }
        .onChange(of: progress >= 1) { wasReached, isReached in
            if isReached && !wasReached { splashTrigger += 1 }
        }
    }

    /// Counts finished days older than a week into the stored archive. On first
    /// launch this reads the whole history once; afterwards only a day or two.
    /// "Day 9 of 30 · No caffeine after 15:00", only while a challenge runs.
    private func challengeLine(today: Date, boundary: DayBoundary) -> String? {
        guard let challenge = ChallengeLog(stored: challengesStored).active,
              !Challenges.isOver(challenge, today: today, calendar: boundary.calendar) else { return nil }
        let day = Challenges.dayNumber(challenge, today: today, calendar: boundary.calendar)
        let name = ChallengeText.title(challenge.kind, rules: HabitRules(stored: habitsStored),
                                       limitMg: challenge.caffeineLimitMg, boundary: boundary)
        return String(localized: "Day \(day) of \(challenge.length) · \(name)")
    }

    private func advanceArchive(today: Date, boundary: DayBoundary) {
        let current = archive
        let limit = DojoArchive.archiveLimit(today: today, calendar: boundary.calendar)
        guard current.throughDay.map({ $0 < limit }) ?? true else { return }
        let from = current.throughDay.map { boundary.interval(forLogicalDay: $0).end } ?? .distantPast
        let to = boundary.interval(forLogicalDay: limit).end
        let descriptor = FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from && $0.timestamp < to })
        let old = (try? context.fetch(descriptor)) ?? []
        // All of them: this is rare, and `dayGoals` only holds the recent ones.
        let rows = (try? context.fetch(FetchDescriptor<DayGoal>())) ?? []
        let goals = DayGoals.make(rows: rows, todayGoal: goalML, today: today, calendar: boundary.calendar)
        let next = current.advanced(through: limit, days: Summaries.daily(entries: old, boundary: boundary),
                                    goals: goals, calendar: boundary.calendar)
        archiveData = (try? JSONEncoder().encode(next)) ?? Data()
    }

    /// Remembers the best goal-day count and celebrates a newly earned belt.
    private func updateRank(goalDays totalGoalDays: Int) {
        bestGoalDays = max(bestGoalDays, totalGoalDays)
        let belt = Belt.belt(forGoalDays: DojoProgress.rankGoalDays(bestTotal: bestGoalDays,
                                                                    currentTotal: totalGoalDays,
                                                                    prestigeBase: prestigeBase))
        if belt.rawValue > awardedBeltRaw {
            awardedBeltRaw = belt.rawValue
            earnedBelt = belt
        }
    }

    /// Prestige (only after the user confirmed in the dojo): ranks start again
    /// at white belt, the prestige level goes up. History and goal days stay.
    private func startPrestige(totalGoalDays: Int) {
        prestigeBase = totalGoalDays
        prestigeLevel += 1
        awardedBeltRaw = Belt.white.rawValue
    }

    /// Workout minutes are only known in suggested mode (read from Apple Health).
    private var hadWorkoutToday: Bool {
        GoalService.isSuggested() && (GoalService.shared.breakdown?.workoutMinutes ?? 0) > 0
    }

    /// "Goal includes +1,000 ml for workouts · +500 ml for heat", when there are extras.
    private var goalExtrasText: String? {
        guard let b = GoalService.shared.breakdown else { return nil }
        var parts: [String] = []
        if b.countedWorkoutML > 0 { parts.append(String(localized: "+\(Format.volume(b.countedWorkoutML)) for workouts")) }
        if b.countedHeatML > 0 { parts.append(String(localized: "+\(Format.volume(b.countedHeatML)) for heat")) }
        if b.coldML > 0 { parts.append(String(localized: "+\(Format.volume(b.coldML)) for cold")) }
        let list = parts.joined(separator: " · ")
        return parts.isEmpty ? nil : String(localized: "Goal includes \(list)")
    }

    /// iOS drops sheets that are presented while the app is still coming to
    /// the foreground. So: wait until the app is active, close whatever sheet
    /// is open, then show the requested screen.
    private func handlePendingAction() {
        guard let action = router.pendingAction, scenePhase == .active else { return }
        router.pendingAction = nil
        let wasShowingSheet = editor != nil || showScanner || showAddDrink || showDojo
        editor = nil
        showScanner = false
        showAddDrink = false
        showDojo = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(wasShowingSheet ? 600 : 300))
            switch action {
            case .newDrink: editor = .newEntry
            case .scan: showScanner = true
            case .addDrink: showAddDrink = true
            }
        }
    }

    /// Opens the next sheet once the current one has gone (iOS ignores a
    /// presentation while another sheet is still closing).
    private func present(_ action: @escaping () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            action()
        }
    }

    /// Scroll target for tapping the ring.
    private static let drinksAnchor = "todaysDrinks"
    /// Scroll target when the Quick log edit mode starts.
    private static let quickLogAnchor = "quickLog"

    private func progressHeader(summary: DaySummary, progress: Double, layers: [FillLayer],
                                legend: [TintTotal], onRingTap: @escaping () -> Void) -> some View {
        VStack(spacing: 16) {
            // Tapping the ring jumps to today's drinks.
            Button(action: onRingTap) {
                ZStack {
                    ProgressRing(progress: progress, layers: layers)
                        .frame(width: 170, height: 170)
                    VStack(spacing: 2) {
                        Text(Format.volume(summary.goalFluidML))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .font(.title2.bold())
                            .contentTransition(.numericText())
                        Text("of \(Format.volume(goalML))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(Format.percent(progress))
                            .font(.caption.bold())
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 130)
                    // The ring has a fixed size, so its text stops growing at some point.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows today's drinks")

            if !legend.isEmpty {
                ColorLegend(totals: legend)
            }

            if GoalService.isSuggested(), let extras = goalExtrasText {
                Label(extras, systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            StatTileRow {
                StatTile(title: "Caffeine", value: Format.mg(summary.caffeineMg), symbol: "bolt.fill")
                Button { showAlcoholInfo = true } label: {
                    StatTile(title: "Std. drinks ⓘ", value: Format.standardDrinks(summary.standardDrinks),
                             symbol: "wineglass.fill")
                }
                .buttonStyle(.plain)
                .alert("Standard drinks", isPresented: $showAlcoholInfo) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(FAQ.standardDrink)
                }
                StatTile(title: "All fluids", value: Format.volume(summary.totalFluidML), symbol: "drop")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var sortedPresets: [DrinkPreset] {
        QuickLogRules.visible(presets)
    }

    /// From the "+" list: shows the saved preset again, or saves this drink as a new one.
    private func addToQuickLog(_ draft: DrinkDraft) {
        let order = QuickLogRules.nextSortOrder(presets)
        if let existing = QuickLogRules.matching(draft, in: presets) {
            existing.sortOrder = order
            existing.isInQuickLog = true
        } else {
            context.insert(draft.makePreset(sortOrder: order))
        }
        try? context.save()
    }

    private func log(_ preset: DrinkPreset) {
        let entry = preset.makeEntry()
        context.insert(entry)
        try? context.save()
        loggedCount += 1
        // Tile checkmark for a moment; "Logged … · Undo" at the bottom of the screen.
        flashedPreset = preset.persistentModelID
        withAnimation(.spring(duration: 0.35)) { router.showLogged(entry) }
        let id = preset.persistentModelID
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if flashedPreset == id { withAnimation { flashedPreset = nil } }
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(PreviewData.container)
}
