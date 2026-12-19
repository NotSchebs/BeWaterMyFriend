import SwiftUI
import WidgetKit

// Watch faces (step 8, 18 Dec 2026): a ring with %, a rectangle with the drop, a corner gauge.
// They read what the watch app saved in its App Group; a tap opens the watch app.

nonisolated struct WatchFaceEntry: TimelineEntry, Sendable {
    var date: Date
    var state: WidgetState
}

nonisolated struct WatchFaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchFaceEntry { WatchFaceEntry(date: .now, state: .empty) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (WatchFaceEntry) -> Void) {
        Task { @MainActor in completion(Self.entry(at: .now)) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<WatchFaceEntry>) -> Void) {
        Task { @MainActor in
            var entries = [Self.entry(at: .now)]
            while entries.count < 5, let next = entries.last?.state.nextChange {
                entries.append(Self.entry(at: next))
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    @MainActor
    private static func entry(at date: Date) -> WatchFaceEntry {
        WatchFaceEntry(date: date, state: WidgetState.make(snapshot: WidgetStore.snapshot(), pending: WidgetStore.pending(), now: date))
    }
}

struct WatchFaceView: View {
    @Environment(\.widgetFamily) private var family
    var state: WidgetState

    init(state: WidgetState) {
        self.state = state
        PaletteStore.shared.use(state.palette)
        UnitStore.shared.use(state.volumeUnit)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular: WatchBarFace(state: state)
            case .accessoryCorner:
                Text(Format.lockRingPercent(state.progress))
                    .font(.title3.weight(.semibold))
                    .widgetCurvesContent()
                    .widgetLabel {
                        // A Gauge here draws the whole arc in one colour with only a dot for the value.
                        ProgressView(value: min(state.progress, 1))
                            .tint(.blue)
                    }
            default: WatchRingFace(state: state)
            }
        }
        .containerBackground(.clear, for: .widget)
    }
}

@main
struct SipSenseiWatchFaces: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SipSenseiWatchFace", provider: WatchFaceProvider()) { entry in
            WatchFaceView(state: entry.state)
        }
        .configurationDisplayName("SipSensei")
        .description("Today's water at a glance.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner])
    }
}
