import SwiftUI
import WidgetKit

nonisolated struct DrinkEntryForWidget: TimelineEntry, Sendable {
    var date: Date
    var state: WidgetState
}

/// One picture now, and new ones when the mood fades or the next day starts.
/// `nonisolated`: WidgetKit calls this off the main thread (see Color(light:dark:)).
nonisolated struct DrinkTimelineProvider: TimelineProvider {
    /// The This week widget: its gallery preview shows sample numbers while Premium is locked.
    var premiumPreview = false

    func placeholder(in context: Context) -> DrinkEntryForWidget {
        DrinkEntryForWidget(date: .now, state: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (DrinkEntryForWidget) -> Void) {
        let sample = premiumPreview && context.isPreview
        Task { @MainActor in
            let entry = Self.entry(at: .now)
            completion(sample && !entry.state.premium ? DrinkEntryForWidget(date: .now, state: .premiumSample(now: .now)) : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<DrinkEntryForWidget>) -> Void) {
        Task { @MainActor in
            var entries = [Self.entry(at: .now)]
            // Follow the changes we can foresee, a few steps ahead.
            while entries.count < 5, let next = entries.last?.state.nextChange {
                entries.append(Self.entry(at: next))
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    @MainActor
    private static func entry(at date: Date) -> DrinkEntryForWidget {
        DrinkEntryForWidget(date: date, state: WidgetState.make(snapshot: WidgetStore.snapshot(),
                                                                pending: WidgetStore.pending(), now: date))
    }
}

struct DrinkWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var state: WidgetState

    init(state: WidgetState) {
        self.state = state
        PaletteStore.shared.use(state.palette)
        UnitStore.shared.use(state.volumeUnit)
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            LockRingView(state: state)
                .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            LockBarView(state: state)
                .containerBackground(.clear, for: .widget)
        default:
            Group {
                switch family {
                case .systemSmall: SmallWidgetView(state: state)
                case .systemMedium: MediumWidgetView(state: state)
                default: LargeWidgetView(state: state)
                }
            }
            .padding(12)
            .fontDesign(.rounded)
            .containerBackground(Dojo.card, for: .widget)
        }
    }
}

struct SipSenseiWidget: Widget {
    var body: some WidgetConfiguration {
        // Old app name on purpose: changing the kind removes placed widgets (kept on 5 Nov).
        StaticConfiguration(kind: "BeWaterMyFriendWidget", provider: DrinkTimelineProvider()) { entry in
            DrinkWidgetView(state: entry.state)
        }
        .configurationDisplayName("SipSensei")
        .description("Today's ring and your ninja drop, with your starred drinks one tap away.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

/// The Caffeine widget moves along the published curve: a picture every 30 minutes,
/// up to the curve's end (an hour after bedtime).
nonisolated struct CaffeineTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> DrinkEntryForWidget {
        DrinkEntryForWidget(date: .now, state: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (DrinkEntryForWidget) -> Void) {
        let sample = context.isPreview
        Task { @MainActor in
            let entry = Self.entry(at: .now)
            completion(sample && (!entry.state.premium || entry.state.caffeine == nil)
                       ? DrinkEntryForWidget(date: .now, state: .premiumSample(now: .now)) : entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<DrinkEntryForWidget>) -> Void) {
        Task { @MainActor in
            let now = Date.now
            let first = Self.entry(at: now)
            let end = first.state.caffeine?.end ?? now
            var entries = [first]
            var next = now.addingTimeInterval(30 * 60)
            while next < end, entries.count < 48 {
                entries.append(Self.entry(at: next))
                next = next.addingTimeInterval(30 * 60)
            }
            // After the curve: the new day's picture (nothing in you yet that the app knows of).
            let day = first.state.nextChange.map { min($0, end) } ?? end
            completion(Timeline(entries: entries, policy: .after(max(day, now.addingTimeInterval(30 * 60)))))
        }
    }

    @MainActor
    private static func entry(at date: Date) -> DrinkEntryForWidget {
        DrinkEntryForWidget(date: date, state: WidgetState.make(snapshot: WidgetStore.snapshot(),
                                                                pending: WidgetStore.pending(), now: date))
    }
}

/// Premium (1.5): this week's water.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SipSenseiWeekWidget", provider: DrinkTimelineProvider(premiumPreview: true)) { entry in
            PremiumWidgetContainer(state: entry.state) { WeekWidgetView(state: entry.state, family: $0) }
        }
        .configurationDisplayName("This week")
        .description("Water each day this week with your goal, and your average. Premium.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

/// Premium (1.5): caffeine now, at bedtime and the latest coffee.
struct CaffeineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SipSenseiCaffeineWidget", provider: CaffeineTimelineProvider()) { entry in
            PremiumWidgetContainer(state: entry.state) { CaffeineWidgetView(state: entry.state, family: $0) }
        }
        .configurationDisplayName("Caffeine")
        .description("Caffeine in you now, at bedtime and your latest coffee for the day. Premium.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

/// Palette, unit and background like the main widget; a tap opens the app.
struct PremiumWidgetContainer<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    var state: WidgetState
    var content: (WidgetFamily) -> Content

    init(state: WidgetState, @ViewBuilder content: @escaping (WidgetFamily) -> Content) {
        self.state = state
        self.content = content
        PaletteStore.shared.use(state.palette)
        UnitStore.shared.use(state.volumeUnit)
    }

    var body: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular:
            content(family).containerBackground(.clear, for: .widget)
        default:
            content(family)
                .padding(12)
                .fontDesign(.rounded)
                .containerBackground(Dojo.card, for: .widget)
        }
    }
}

@main
struct SipSenseiWidgetBundle: WidgetBundle {
    var body: some Widget {
        SipSenseiWidget()
        WeekWidget()
        CaffeineWidget()
    }
}
