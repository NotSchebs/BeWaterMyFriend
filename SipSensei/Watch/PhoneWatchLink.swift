import Foundation
import WatchConnectivity

/// The phone's side of the Apple Watch app (step 8, 18 Dec 2026; rules in `WatchSync`).
/// Sends the watch the widget snapshot plus the notes already saved as drinks; a note from the
/// watch becomes a widget note (`WidgetStore.addPending`), so it's counted at once and saved as a
/// drink the same way as a widget tap. Nothing here touches the database directly.
@MainActor
final class PhoneWatchLink: NSObject {
    static let shared = PhoneWatchLink()
    static let noteArrived = Notification.Name("watchNoteArrived")
    private static let appliedKey = "watchAppliedNotes"

    func start() {
        guard WCSession.isSupported(), WCSession.default.delegate == nil else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Notes (from a widget or the watch) just saved as drinks.
    func markApplied(_ ids: [UUID], defaults: UserDefaults = WidgetStore.shared) {
        let old = (defaults.stringArray(forKey: Self.appliedKey) ?? []).compactMap(UUID.init)
        defaults.set(WatchSync.remember(ids, in: old).map(\.uuidString), forKey: Self.appliedKey)
    }

    /// The latest snapshot to the watch. Only the newest application context is kept by iOS,
    /// so sending often is cheap. Does nothing without a paired watch with the app.
    func send(_ snapshot: WidgetSnapshot, defaults: UserDefaults = WidgetStore.shared) {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated, session.isPaired, session.isWatchAppInstalled
        else { return }
        let applied = (defaults.stringArray(forKey: Self.appliedKey) ?? []).compactMap(UUID.init)
        try? session.updateApplicationContext(WatchSync.message(WatchSync.Context(snapshot: snapshot, applied: applied)))
    }
}

extension PhoneWatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if let snapshot = WidgetStore.snapshot() { PhoneWatchLink.shared.send(snapshot) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let note = WatchSync.note(from: userInfo) else { return }
        Task { @MainActor in
            // The same note twice (a resend) is only counted once.
            guard !WidgetStore.pending().contains(where: { $0.id == note.id }) else { return }
            WidgetStore.addPending(note)
            NotificationCenter.default.post(name: PhoneWatchLink.noteArrived, object: nil)
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()  // switched to another watch
    }
}
