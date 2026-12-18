import SwiftUI

// The Apple Watch app and its watch faces (step 8, 18 Dec 2026). Shared with the watch
// targets (membership exceptions) so the app's tests can draw them too. Plain SwiftUI only.

/// The watch app's one screen: today's ring with the drop, then the three ★ drinks.
struct WatchHomeView: View {
    var state: WidgetState
    /// The note just logged, while its Undo lasts.
    var justLogged: WidgetDrink?
    var log: (WidgetDrink) -> Void = { _ in }
    var undo: () -> Void = {}

    var body: some View {
        ScrollView { content }
        .safeAreaInset(edge: .bottom) { undoBar }
    }

    /// Outside the ScrollView too, so the tests can draw it (ImageRenderer can't draw scrolling views).
    var content: some View {
            VStack(spacing: 10) {
                ZStack {
                    ProgressRing(progress: state.progress, lineWidth: 9, layers: state.layers)
                    NinjaDrop(progress: min(state.progress, 1), belt: state.belt, layers: state.layers,
                              mood: state.mood, prestige: state.prestige, animated: false)
                        .frame(width: 38, height: 50)
                        .offset(x: -2)
                }
                .frame(width: 100, height: 100)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Format.volume(state.ml)) of \(Format.volume(state.goalML)), \(Format.percent(state.progress))")
                VStack(spacing: 0) {
                    Text(Format.volume(state.ml)).font(.headline).monospacedDigit()
                    Text("of \(Format.volume(state.goalML))").font(.caption2).foregroundStyle(.secondary)
                }
                if state.quickDrinks.isEmpty {
                    Text("Star drinks in the iPhone app's Quick log to log them here.")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                ForEach(state.quickDrinks, id: \.starNumber) { drink in
                    Button { log(drink) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: drink.category.symbolName)
                                .foregroundStyle(drink.category.tint.iconColor)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(drink.name).font(.footnote.weight(.semibold)).lineLimit(1)
                                Text(Format.volume(drink.volumeML)).font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "plus.circle.fill").foregroundStyle(Dojo.water)
                        }
                    }
                    .accessibilityLabel("Log \(drink.name), \(Format.volume(drink.volumeML))")
                }
            }
            .fontDesign(.rounded)
    }

    @ViewBuilder var undoBar: some View {
            if let justLogged {
                Button(action: undo) {
                    Text("Logged \(Format.volume(justLogged.volumeML)) · **Undo**")
                        .font(.caption2)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Dojo.ink)
                .accessibilityIdentifier("watchUndo")
            }
    }
}

/// Watch face, small circle: the ring with today's %.
struct WatchRingFace: View {
    var state: WidgetState

    var body: some View {
        Gauge(value: min(state.progress, 1)) { EmptyView() }
            .gaugeStyle(.accessoryCircularCapacity)
            .overlay {
                Text(Format.lockRingPercent(state.progress))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .fixedSize()
            }
            .accessibilityLabel("\(Format.percent(state.progress)) of today's goal")
    }
}

/// Watch face, rectangle: the drop, "1.2 of 2 L" and a bar.
struct WatchBarFace: View {
    var state: WidgetState

    var body: some View {
        HStack(spacing: 8) {
            NinjaDrop(progress: min(state.progress, 1), belt: state.belt, layers: state.layers,
                      mood: state.mood, prestige: state.prestige, animated: false)
                .frame(width: 26, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Format.volume(state.ml)) of \(Format.volume(state.goalML))")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Gauge(value: min(state.progress, 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
