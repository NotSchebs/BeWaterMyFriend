import Foundation

/// What the phone and the watch tell each other (Apple Watch, 18 Dec 2026, step 8).
/// The phone stays the only place drinks are saved, like with the widgets:
/// - the phone sends the widget snapshot, plus the ids of watch notes it has turned into drinks;
/// - a tap on the watch is a note (`WidgetDrink`), kept on the watch and counted there at once,
///   sent after the 3-second Undo, and forgotten once the phone says it's a real drink.
/// Pure and tested; WatchConnectivity itself lives in `PhoneWatchLink` and the watch app.
nonisolated enum WatchSync {
    static let undoSeconds: TimeInterval = 3
    /// How many applied note ids the phone remembers and keeps sending.
    static let appliedLimit = 50

    struct Context: Codable, Equatable, Sendable {
        var snapshot: WidgetSnapshot
        /// Watch notes the phone has saved as drinks, newest last.
        var applied: [UUID]
    }

    private static let contextKey = "context"
    private static let noteKey = "note"

    // MARK: Phone → watch

    static func message(_ context: Context) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(context) else { return [:] }
        return [contextKey: data]
    }

    static func context(from message: [String: Any]) -> Context? {
        (message[contextKey] as? Data).flatMap { try? JSONDecoder().decode(Context.self, from: $0) }
    }

    /// The watch keeps only notes the phone hasn't saved yet.
    static func stillPending(_ pending: [WidgetDrink], applied: [UUID]) -> [WidgetDrink] {
        let done = Set(applied)
        return pending.filter { !done.contains($0.id) }
    }

    /// The phone's list of applied ids: new ones added, the oldest dropped past the limit.
    static func remember(_ new: [UUID], in old: [UUID]) -> [UUID] {
        Array((old + new.filter { !old.contains($0) }).suffix(appliedLimit))
    }

    // MARK: Watch → phone

    static func message(_ note: WidgetDrink) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(note) else { return [:] }
        return [noteKey: data]
    }

    static func note(from message: [String: Any]) -> WidgetDrink? {
        (message[noteKey] as? Data).flatMap { try? JSONDecoder().decode(WidgetDrink.self, from: $0) }
    }

    /// Notes old enough to send: their Undo is over.
    static func readyToSend(_ pending: [WidgetDrink], sent: Set<UUID>, now: Date) -> [WidgetDrink] {
        pending.filter { !sent.contains($0.id) && now.timeIntervalSince($0.timestamp) >= undoSeconds }
    }
}
