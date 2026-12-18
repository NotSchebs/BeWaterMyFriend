import Foundation
import SwiftData
import WidgetKit

/// The app's side of the widgets: tells them today's numbers, and collects the
/// drinks logged from them. See `WidgetData`.
enum WidgetBridge {
    /// Builds the snapshot from recent drinks only (performance).
    static func makeSnapshot(context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now,
                             palette: DrinkPalette = PaletteStore.shared.active,
                             volumeUnit: VolumeUnit = UnitStore.shared.unit) -> WidgetSnapshot {
        let boundary = DayBoundary.current(defaults: defaults)
        let todayStart = boundary.interval(forLogicalDay: boundary.logicalDay(for: now)).start
        // Earlier drinks can still affect the mood.
        let from = min(todayStart, now.addingTimeInterval(-max(CompanionLogic.drunkWindow, CompanionLogic.caffeineWindow)))
        let descriptor = FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from },
                                                     sortBy: [SortDescriptor(\.timestamp)])
        let recent = (try? context.fetch(descriptor)) ?? []
        let presets = (try? context.fetch(FetchDescriptor<DrinkPreset>())) ?? []
        let goalDays = max(defaults.integer(forKey: SettingsKey.dojoBestGoalDays)
                           - defaults.integer(forKey: SettingsKey.prestigeBaseGoalDays), 0)
        return WidgetSnapshot(
            goalML: defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML,
            dayEndMinutes: boundary.dayEndMinutes,
            beltRaw: Belt.belt(forGoalDays: goalDays).rawValue,
            prestige: defaults.integer(forKey: SettingsKey.prestigeLevel),
            palette: palette,
            volumeUnit: volumeUnit,
            recent: recent.map(WidgetDrink.init(entry:)),
            quickDrinks: DrinkStars.widgetDrinks(presets).enumerated().map { index, preset in
                var drink = WidgetDrink(preset: preset, now: now)
                drink.starNumber = index + 1
                return drink
            },
            week: week(context: context, defaults: defaults, boundary: boundary, today: boundary.logicalDay(for: now)),
            caffeine: caffeine(context: context, defaults: defaults, boundary: boundary, today: boundary.logicalDay(for: now)),
            premium: PremiumAccess.isUnlocked(.stats)
        )
    }

    /// This week's days for the Week widget: only this week's drinks and goals are fetched.
    static func week(context: ModelContext, defaults: UserDefaults, boundary: DayBoundary, today: Date) -> [WidgetDay] {
        let calendar = boundary.calendar
        guard let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start else { return [] }
        let from = boundary.interval(forLogicalDay: start).start
        let entries = (try? context.fetch(FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from }))) ?? []
        let todayGoal = defaults.object(forKey: SettingsKey.dailyGoalML) as? Double ?? SettingsDefault.dailyGoalML
        let startKey = DayGoals.key(for: start, calendar: calendar)
        let rows = (try? context.fetch(FetchDescriptor<DayGoal>(predicate: #Predicate { $0.dayKey >= startKey }))) ?? []
        let goals = DayGoals.make(rows: rows, todayGoal: todayGoal,
                                  today: today, calendar: calendar)
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let summary = Summaries.summary(forLogicalDay: day, entries: entries, boundary: boundary)
            return WidgetDay(day: day, ml: summary.entryCount > 0 && day <= today ? summary.goalFluidML : nil,
                             goalML: goals.goal(for: day))
        }
    }

    /// Today's caffeine curve and latest coffee for the Caffeine widget. Fixed steps from the
    /// day's start, so publishing again without new drinks gives the same snapshot.
    /// shortcut: bedtime from the setting only (Health's usual bedtime needs an async read); upgrade if users ask.
    static func caffeine(context: ModelContext, defaults: UserDefaults, boundary: DayBoundary, today: Date) -> WidgetCaffeine {
        let start = boundary.interval(forLogicalDay: today).start
        let from = start.addingTimeInterval(-24 * 3600)
        let entries = ((try? context.fetch(FetchDescriptor<DrinkEntry>(predicate: #Predicate { $0.timestamp >= from }))) ?? [])
            .filter { $0.caffeineMg > 0 }
        let speed = CaffeineSpeed.stored(defaults.string(forKey: SettingsKey.caffeineSpeed))
        let bedtimeMinutes = defaults.object(forKey: SettingsKey.bedtimeMinutes) as? Int ?? 23 * 60
        let bedtime = Sleep.bedtime(bedtimeMinutes, on: today, boundary: boundary)
        let curve = StatsExtras.caffeineCurve(entries: entries, from: start, to: bedtime.addingTimeInterval(3600), speed: speed)
        let already = StatsExtras.caffeineLeft(entries: entries, at: bedtime, speed: speed)
        return WidgetCaffeine(start: start, mg: curve.map { ($0.mg * 10).rounded() / 10 }, bedtime: bedtime,
                              latestCoffee: CaffeineInsights.latestCoffee(alreadyAtBedtime: already, bedtime: bedtime, speed: speed))
    }

    /// Tells the widgets, but only if something changed: `quickDrinks` carry no
    /// meaningful time or id, so those are left out of the comparison.
    static func publish(context: ModelContext, store: UserDefaults = WidgetStore.shared) {
        let snapshot = makeSnapshot(context: context)
        guard !isSame(snapshot, WidgetStore.snapshot(in: store)) else { return }
        WidgetStore.save(snapshot, in: store)
        WidgetCenter.shared.reloadAllTimelines()
        PhoneWatchLink.shared.send(snapshot, defaults: store)
    }

    static func isSame(_ a: WidgetSnapshot, _ b: WidgetSnapshot?) -> Bool {
        guard let b else { return false }
        func plain(_ s: WidgetSnapshot) -> WidgetSnapshot {
            var s = s
            let fixed = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
            s.recent = s.recent.map { var d = $0; d.id = fixed; return d }
            s.quickDrinks = s.quickDrinks.map { var d = $0; d.id = fixed; d.timestamp = .distantPast; return d }
            return s
        }
        return plain(a) == plain(b)
    }

    /// Drinks logged from a widget become real drinks (and go to Health from here).
    static func drainPending(context: ModelContext, store: UserDefaults = WidgetStore.shared) {
        let pending = WidgetStore.pending(in: store)
        guard !pending.isEmpty else { return }
        pending.forEach { context.insert($0.makeEntry()) }
        // Only forgotten once they are safely saved.
        guard (try? context.save()) != nil else { return }
        WidgetStore.removePending(ids: Set(pending.map(\.id)), in: store)
        // The watch forgets its notes once they're real drinks (WatchSync).
        PhoneWatchLink.shared.markApplied(pending.map(\.id), defaults: store)
    }
}
