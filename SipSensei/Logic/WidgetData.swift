import Foundation

// What the app and the widgets share, through an App Group folder. The widgets
// never touch the drink database, so the user's data stays where it always was:
// - the app leaves a small snapshot of today (`WidgetSnapshot`),
// - a widget button only leaves a note (`pending`), which the app turns into a
//   real drink when it opens. Until then the widget simply counts it too.

/// A drink as the widgets know it: a star to log, or something drunk recently.
nonisolated struct WidgetDrink: Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var categoryRaw: String
    var volumeML: Double
    var alcoholPercent: Double?
    var hydrationPercent: Double?
    var powderGrams: Double?
    var nutrients: Nutrients
    var barcode: String?
    var timestamp: Date
    /// Its star (1–3) for the widget buttons; nil for recent drinks.
    var starNumber: Int?
    /// The preset's price (database version 3). Optional, so notes and snapshots
    /// saved before prices existed still decode.
    var price: Double?

    var category: DrinkCategory { DrinkCategory(rawValue: categoryRaw) ?? .other }
}

extension WidgetDrink {
    init(entry: DrinkEntry) {
        self.init(name: entry.name, categoryRaw: entry.categoryRaw, volumeML: entry.volumeML,
                  alcoholPercent: entry.alcoholPercent, hydrationPercent: entry.hydrationPercent,
                  powderGrams: entry.powderGrams, nutrients: entry.nutrientsPer100ml,
                  barcode: entry.barcode, timestamp: entry.timestamp, price: entry.price)
    }

    init(preset: DrinkPreset, now: Date) {
        self.init(name: preset.name, categoryRaw: preset.categoryRaw, volumeML: preset.volumeML,
                  alcoholPercent: preset.alcoholPercent, hydrationPercent: preset.hydrationPercent,
                  powderGrams: preset.powderGrams, nutrients: preset.nutrientsPer100ml,
                  barcode: preset.barcode, timestamp: now, price: preset.price)
    }

    /// A real drink, like tapping the preset in the Quick log.
    func makeEntry() -> DrinkEntry {
        let entry = DrinkEntry(timestamp: timestamp, name: name, category: category, volumeML: volumeML,
                               alcoholPercent: alcoholPercent, hydrationPercent: hydrationPercent, powderGrams: powderGrams,
                               nutrientsPer100ml: nutrients, source: barcode == nil ? .preset : .scan, barcode: barcode)
        entry.price = price
        return entry
    }
}

/// What the app last told the widgets.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    var goalML: Double
    var dayEndMinutes: Int
    var beltRaw: Int
    var prestige: Int
    /// nil in a snapshot saved before palettes existed.
    var palette: DrinkPalette?
    /// nil in a snapshot saved before units existed: ml.
    var volumeUnit: VolumeUnit?
    /// Today's drinks, plus earlier ones that can still affect the drop's mood.
    var recent: [WidgetDrink]
    /// Up to three: the Quick log's top three (the stars), in order.
    var quickDrinks: [WidgetDrink]
    /// For the Premium widgets (1.5). Optional, so older snapshots still decode.
    /// The 7 days of the current week (the user's start of week), future days without amounts.
    var week: [WidgetDay]?
    var caffeine: WidgetCaffeine?
    /// `PremiumAccess.isUnlocked(.stats)` when the app published; the widget can't ask the store.
    var premium: Bool?
}

/// One day of the week on the Week widget. `ml` is nil on a day without drinks ("no data").
nonisolated struct WidgetDay: Codable, Equatable, Sendable {
    var day: Date
    var ml: Double?
    var goalML: Double
}

/// Today's estimated caffeine, worked out in the app (the caffeine maths stays there):
/// one value every 15 minutes from `start`, through an hour after bedtime.
nonisolated struct WidgetCaffeine: Codable, Equatable, Sendable {
    static let step: TimeInterval = 15 * 60
    var start: Date
    var mg: [Double]
    var bedtime: Date
    /// The latest time for a 100 mg coffee that leaves under 50 mg at bedtime; nil if none.
    var latestCoffee: Date?

    var end: Date { start.addingTimeInterval(Double(max(mg.count - 1, 0)) * Self.step) }

    /// The value at the step at or before `time` (the first before the curve, the last after it).
    func mg(at time: Date) -> Double {
        guard !mg.isEmpty else { return 0 }
        let index = Int((time.timeIntervalSince(start) / Self.step).rounded(.down))
        return mg[min(max(index, 0), mg.count - 1)]
    }

    var atBedtime: Double { mg(at: bedtime) }
}

/// The shared folder.
nonisolated enum WidgetStore {
    /// Old app name on purpose: installed widgets share this App Group (kept on 5 Nov).
    static let groupID = "group.com.notschebs.BeWaterMyFriend"
    private static let snapshotKey = "widgetSnapshot"
    private static let pendingKey = "widgetPendingDrinks"

    static var shared: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    static func snapshot(in defaults: UserDefaults = shared) -> WidgetSnapshot? {
        defaults.data(forKey: snapshotKey).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    static func save(_ snapshot: WidgetSnapshot, in defaults: UserDefaults = shared) {
        defaults.set(try? JSONEncoder().encode(snapshot), forKey: snapshotKey)
    }

    /// Delete all data: the widgets go back to empty until the app publishes again.
    static func clear(in defaults: UserDefaults = shared) {
        defaults.removeObject(forKey: snapshotKey)
        defaults.removeObject(forKey: pendingKey)
    }

    static func pending(in defaults: UserDefaults = shared) -> [WidgetDrink] {
        defaults.data(forKey: pendingKey).flatMap { try? JSONDecoder().decode([WidgetDrink].self, from: $0) } ?? []
    }

    static func addPending(_ drink: WidgetDrink, in defaults: UserDefaults = shared) {
        setPending(pending(in: defaults) + [drink], in: defaults)
    }

    /// Only the given drinks: one logged in the meantime stays.
    static func removePending(ids: Set<UUID>, in defaults: UserDefaults = shared) {
        setPending(pending(in: defaults).filter { !ids.contains($0.id) }, in: defaults)
    }

    private static func setPending(_ drinks: [WidgetDrink], in defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(drinks), forKey: pendingKey)
    }
}

/// What a widget shows at one moment, worked out with the same rules as the
/// Today screen (pure and tested).
nonisolated struct WidgetState: Sendable {
    var ml: Double
    var goalML: Double
    var layers: [FillLayer]
    var totals: [TintTotal]
    var mood: CompanionMood
    var message: String
    var caffeineMg: Double
    var standardDrinks: Double
    var totalFluidML: Double
    var belt: Belt
    var prestige: Int
    var palette: DrinkPalette = .dojo
    var volumeUnit: VolumeUnit = .ml
    var quickDrinks: [WidgetDrink]
    /// When this picture goes out of date: the mood fades or a new day starts.
    var nextChange: Date?
    /// Premium widgets (1.5). Empty / nil before the app has published them.
    var week: [WidgetDay] = []
    var caffeine: WidgetCaffeine?
    var premium = false
    /// The moment this picture is for (the Caffeine widget reads its curve here).
    var now: Date = .now

    var progress: Double { goalML > 0 ? ml / goalML : 0 }

    /// Before the app has told the widgets anything.
    static let empty = WidgetState(ml: 0, goalML: 2000, layers: [], totals: [], mood: .calm,
                                   message: String(localized: "Open the app once to start."), caffeineMg: 0, standardDrinks: 0,
                                   totalFluidML: 0, belt: .white, prestige: 0, quickDrinks: [],
                                   nextChange: nil)
}

extension WidgetState {
    static func make(snapshot: WidgetSnapshot?, pending: [WidgetDrink], now: Date,
                     calendar: Calendar = .current) -> WidgetState {
        guard let snapshot else { return .empty }
        let boundary = DayBoundary(dayEndMinutes: snapshot.dayEndMinutes, calendar: calendar)
        let entries = (snapshot.recent + pending).map { $0.makeEntry() }
        let today = boundary.logicalDay(for: now)
        let interval = boundary.interval(forLogicalDay: today)
        let todays = entries.filter { interval.start <= $0.timestamp && $0.timestamp < interval.end }
        let summary = Summaries.summary(forLogicalDay: today, entries: todays, boundary: boundary)
        let moodState = CompanionLogic.moodState(entries: entries, now: now)
        let progress = summary.progress(goalML: snapshot.goalML)
        let changes = [moodState.until, interval.end].compactMap { $0 }.filter { $0 > now }
        return WidgetState(ml: summary.goalFluidML, goalML: snapshot.goalML,
                           layers: CompanionLogic.fillLayers(entries: todays, goalML: snapshot.goalML),
                           totals: CompanionLogic.tintTotals(entries: todays),
                           mood: moodState.mood,
                           message: CompanionLines.todayMessage(mood: moodState.mood, progress: progress),
                           caffeineMg: summary.caffeineMg, standardDrinks: summary.standardDrinks,
                           totalFluidML: summary.totalFluidML,
                           belt: Belt(rawValue: snapshot.beltRaw) ?? .white, prestige: snapshot.prestige,
                           palette: snapshot.palette ?? .dojo, volumeUnit: snapshot.volumeUnit ?? .ml, quickDrinks: snapshot.quickDrinks,
                           nextChange: changes.min(),
                           week: week(snapshot.week ?? [], today: today, todayML: summary.entryCount > 0 ? summary.goalFluidML : nil,
                                      goalML: snapshot.goalML, calendar: calendar),
                           caffeine: snapshot.caffeine.flatMap { now < $0.end ? $0 : nil },
                           premium: snapshot.premium ?? false, now: now)
    }

    /// Made-up numbers for a Premium widget's preview in the widget gallery, so a free user
    /// sees what the widget shows (placed widgets stay locked).
    static func premiumSample(now: Date, calendar: Calendar = .current) -> WidgetState {
        var state = WidgetState.empty
        state.premium = true
        state.now = now
        let today = calendar.startOfDay(for: now)
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let amounts = [2150.0, 1700, 2400, 1900, 2050, 1600, 2200]
        state.week = (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map {
                WidgetDay(day: $0, ml: $0 <= today ? amounts[offset] : nil, goalML: 2000)
            }
        }
        let mg = (0..<97).map { step -> Double in
            let hours = Double(step) / 4
            return hours < 8 ? 0 : (hours < 8.75 ? 95 * (hours - 8) / 0.75 : 95 * pow(0.5, (hours - 8.75) / 5))
        }
        state.caffeine = WidgetCaffeine(start: today, mg: mg, bedtime: today.addingTimeInterval(23 * 3600),
                                        latestCoffee: today.addingTimeInterval(16 * 3600))
        return state
    }

    /// The published week with today's live amount (drinks logged from the widget count too).
    /// After the week has turned, a new week with only today's amount: the app fills it in when it opens.
    static func week(_ days: [WidgetDay], today: Date, todayML: Double?, goalML: Double, calendar: Calendar) -> [WidgetDay] {
        guard let first = days.first?.day else { return [] }
        let weeksOn = max((calendar.dateComponents([.day], from: first, to: today).day ?? 0) / 7, 0)
        let start = calendar.date(byAdding: .day, value: 7 * weeksOn, to: first) ?? first
        return (0..<7).compactMap { offset -> WidgetDay? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            if calendar.isDate(day, inSameDayAs: today) { return WidgetDay(day: day, ml: todayML, goalML: goalML) }
            let stored = weeksOn == 0 ? days.first { calendar.isDate($0.day, inSameDayAs: day) } : nil
            return WidgetDay(day: day, ml: day < today ? stored?.ml : nil, goalML: stored?.goalML ?? goalML)
        }
    }
}
