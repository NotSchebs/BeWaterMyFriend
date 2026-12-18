import SwiftUI
import WatchConnectivity
import WatchKit
import WidgetKit

// The Apple Watch app (step 8, 18 Dec 2026): today's ring and the three ★ drinks.
// The phone stays the only place drinks are saved (`WatchSync`).

@main
struct SipSenseiWatchApp: App {
    @State private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            WatchHomeView(state: model.state, justLogged: model.justLogged,
                          log: { model.log($0) }, undo: { model.undo() })
        }
    }
}

/// The watch's side: the last snapshot from the phone, notes waiting to be sent, the Undo.
/// Snapshot and notes live in the watch's App Group (`WidgetStore`), so the watch faces read them too.
@MainActor @Observable
final class WatchModel: NSObject {
    static let shared = WatchModel()

    private(set) var state = WidgetState.empty
    private(set) var justLogged: WidgetDrink?
    @ObservationIgnored private var undoTask: Task<Void, Never>?
    @ObservationIgnored private let sentKey = "watchSentNotes"

    override init() {
        super.init()
        refresh()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func refresh() {
        state = WidgetState.make(snapshot: WidgetStore.snapshot(), pending: WidgetStore.pending(), now: .now)
        PaletteStore.shared.use(state.palette)
        UnitStore.shared.use(state.volumeUnit)
    }

    /// A tap: counted at once, sent to the phone once the Undo is over.
    func log(_ drink: WidgetDrink) {
        var note = drink
        note.id = UUID()
        note.timestamp = .now
        note.starNumber = nil
        WidgetStore.addPending(note)
        justLogged = note
        WKInterfaceDevice.current().play(.click)
        changed()
        undoTask?.cancel()
        undoTask = Task {
            try? await Task.sleep(for: .seconds(WatchSync.undoSeconds))
            guard !Task.isCancelled else { return }
            justLogged = nil
            sendReady()
        }
    }

    func undo() {
        guard let note = justLogged else { return }
        undoTask?.cancel()
        WidgetStore.removePending(ids: [note.id])
        justLogged = nil
        changed()
    }

    /// `transferUserInfo` queues: it arrives even if the phone is away or the app is closed.
    func sendReady() {
        guard WCSession.default.activationState == .activated else { return }
        var sent = Set((WidgetStore.shared.stringArray(forKey: sentKey) ?? []).compactMap(UUID.init))
        for note in WatchSync.readyToSend(WidgetStore.pending(), sent: sent, now: .now) {
            WCSession.default.transferUserInfo(WatchSync.message(note))
            sent.insert(note.id)
        }
        WidgetStore.shared.set(sent.map(\.uuidString), forKey: sentKey)
    }

    fileprivate func received(_ context: WatchSync.Context) {
        WidgetStore.save(context.snapshot)
        let applied = Set(context.applied)
        WidgetStore.removePending(ids: applied)
        let sent = (WidgetStore.shared.stringArray(forKey: sentKey) ?? []).filter { !applied.contains(UUID(uuidString: $0) ?? UUID()) }
        WidgetStore.shared.set(sent, forKey: sentKey)
        changed()
    }

    private func changed() {
        refresh()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let context = WatchSync.context(from: session.receivedApplicationContext)
        Task { @MainActor in
            if let context { WatchModel.shared.received(context) }
            WatchModel.shared.sendReady()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let context = WatchSync.context(from: applicationContext) else { return }
        Task { @MainActor in WatchModel.shared.received(context) }
    }
}
