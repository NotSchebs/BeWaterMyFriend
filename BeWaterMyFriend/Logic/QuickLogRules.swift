import Foundation

/// Rules for the Quick log grid and for finding drinks the user already has.
enum QuickLogRules {
    /// The grid shows at most this many presets.
    static let maxItems = 12

    /// Presets shown in the grid, in the user's order, at most `maxItems`.
    static func visible(_ presets: [DrinkPreset]) -> [DrinkPreset] {
        Array(ordered(presets).filter(\.isInQuickLog).prefix(maxItems))
    }

    private static func ordered(_ presets: [DrinkPreset]) -> [DrinkPreset] {
        presets.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    /// Saves a new Quick log order. Hidden presets keep their place in the Settings
    /// list, because both screens share `sortOrder`.
    static func reorder(_ newOrder: [DrinkPreset], in presets: [DrinkPreset]) {
        var remaining = newOrder[...]
        let list = ordered(presets).map { preset in
            guard newOrder.contains(where: { $0 === preset }), let next = remaining.popFirst() else { return preset }
            return next
        }
        for (index, preset) in list.enumerated() { preset.sortOrder = index }
    }

    /// Where everything is after `item` was dragged to `slot`: it takes that place and
    /// the ones in between shift over, like icons on the home screen.
    static func moved<Item: Equatable>(_ item: Item, toSlot slot: Int, in order: [Item]) -> [Item] {
        var result = order
        guard let from = result.firstIndex(of: item), result.indices.contains(slot) else { return order }
        result.remove(at: from)
        result.insert(item, at: slot)
        return result
    }

    /// For adding at the end of the Quick log.
    static func nextSortOrder(_ presets: [DrinkPreset]) -> Int {
        (presets.map(\.sortOrder).max() ?? -1) + 1
    }

    /// The preset that is exactly this drink: same barcode, or same name, type and
    /// amount. "Coffee 500 ml" is a different Quick log tile from "Coffee 250 ml".
    static func matching(_ draft: DrinkDraft, in presets: [DrinkPreset]) -> DrinkPreset? {
        if let barcode = draft.barcode, let match = presets.first(where: { $0.barcode == barcode }) {
            return match
        }
        let key = normalized(draft.name)
        return presets.first {
            normalized($0.name) == key && $0.category == draft.category && Int($0.volumeML) == Int(draft.volumeML)
        }
    }

    static func isFull(_ presets: [DrinkPreset]) -> Bool {
        presets.filter(\.isInQuickLog).count >= maxItems
    }

    /// The preset this drink already belongs to: same barcode, or same name and type.
    static func existingPreset(barcode: String?, name: String, category: DrinkCategory,
                               in presets: [DrinkPreset]) -> DrinkPreset? {
        if let barcode, let match = presets.first(where: { $0.barcode == barcode }) {
            return match
        }
        let key = normalized(name)
        return presets.first { normalized($0.name) == key && $0.category == category }
    }

    static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).lowercased()
    }
}

/// The stars are the Quick log's first three spots: ★1 is spot 1, and so on. They are
/// the widgets' quick-log buttons in that order (Small shows ★1, Medium ★1 to ★3).
/// Moving a drink into the top three stars it; the drink pushed to spot 4 loses its star.
enum DrinkStars {
    static let maxStars = 3

    static func starred(_ presets: [DrinkPreset]) -> [DrinkPreset] {
        Array(QuickLogRules.visible(presets).prefix(maxStars))
    }

    /// 1, 2 or 3, or nil when the drink isn't in the top three.
    static func number(of preset: DrinkPreset, in presets: [DrinkPreset]) -> Int? {
        starred(presets).firstIndex { $0 === preset }.map { $0 + 1 }
    }

    /// The drinks the widgets show.
    static func widgetDrinks(_ presets: [DrinkPreset]) -> [DrinkPreset] {
        starred(presets)
    }

    /// Once after the update: drinks that had a numbered star (or an even older
    /// favourite heart) move to the top spots in star order, so the widgets keep
    /// showing the same drinks. The old fields are cleared, so this runs only once.
    /// Returns true if anything changed.
    @discardableResult
    static func migrateToPositions(_ presets: [DrinkPreset]) -> Bool {
        let byOrder = presets.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        let numbered = byOrder.filter { $0.starNumber != nil }.sorted { ($0.starNumber ?? 0) < ($1.starNumber ?? 0) }
        let favourites = byOrder.filter { $0.isFavourite && $0.starNumber == nil }
        guard !numbered.isEmpty || !favourites.isEmpty else { return false }
        let stars = Array((numbered + favourites).prefix(maxStars))
        for preset in presets {
            preset.starNumber = nil
            preset.isFavourite = false
        }
        // A star hidden from the Quick log comes back; a full grid makes room at its end.
        for star in stars where !star.isInQuickLog {
            if QuickLogRules.isFull(presets),
               let last = QuickLogRules.visible(presets).last(where: { shown in !stars.contains { $0 === shown } }) {
                last.isInQuickLog = false
            }
            star.isInQuickLog = true
        }
        let rest = byOrder.filter { preset in !stars.contains { $0 === preset } }
        for (index, preset) in (stars + rest).enumerated() { preset.sortOrder = index }
        return true
    }
}

/// How far back drinks can be logged or moved, so goal days and belts can't be
/// collected by back-filling old days.
nonisolated enum LogTimeLimit {
    /// Today plus this many previous days.
    static let daysBack = 2

    /// The earliest moment a drink may be logged at (start of the logical day `daysBack` days ago).
    static func earliest(now: Date, boundary: DayBoundary) -> Date {
        let today = boundary.logicalDay(for: now)
        let first = boundary.calendar.date(byAdding: .day, value: -daysBack, to: today) ?? today
        return boundary.interval(forLogicalDay: first).start
    }

    /// The allowed range for the time picker. An entry that is already older keeps
    /// its own time as the lower bound (it can be edited, but not moved further back).
    static func range(now: Date, boundary: DayBoundary, existing: Date? = nil) -> ClosedRange<Date> {
        let lower = min(earliest(now: now, boundary: boundary), existing ?? .distantFuture)
        return lower...max(now, existing ?? now)
    }
}
