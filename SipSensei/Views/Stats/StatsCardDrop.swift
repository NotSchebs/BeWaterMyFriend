import SwiftUI

/// The drop's pose on a Stats card that isn't about one bar (6 Nov 2026).
/// Static (no repeating animation, so no CPU): props are drawn around him.
/// `StatsCompanion.pose` decides which pose a card gets.
struct StatsCardDrop: View {
    var pose: StatsCompanion.Pose
    var belt: Belt
    /// His fill, e.g. the water share.
    var progress: Double = 0.7
    /// Changes on every tap: a little gulp.
    var reaction: Int = 0

    var body: some View {
        ZStack {
            NinjaDrop(progress: progress, belt: belt, mood: mood, reaction: reaction, animated: false, face: face)
                .frame(width: 30, height: 40)
                .rotationEffect(.degrees(tilt), anchor: .bottom)
            props
        }
        .frame(width: 58, height: 52)
        .accessibilityHidden(true)
    }

    private var mood: CompanionMood {
        switch pose {
        case .jittery: .hyper
        case .flexing: .strong
        case .proud: .charged
        default: .calm
        }
    }

    private var face: NinjaDrop.Face {
        switch pose {
        case .asleep: .asleep
        case .concerned: .worried
        case .proud, .relaxed: .proud
        default: .auto
        }
    }

    private var tilt: Double {
        switch pose {
        case .peekWithCup: -10
        case .relaxed: 8
        case .asleep: -6
        case .sprinting: 10
        default: 0
        }
    }

    @ViewBuilder
    private var props: some View {
        switch pose {
        case .asleep:
            Text(verbatim: "z z")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
                .offset(x: 20, y: -18)
        case .peekWithCup:
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 13))
                .foregroundStyle(DrinkTint.water.iconColor)
                .offset(x: 18, y: 8)
        case .studying:
            MagnifyingGlass()
                .frame(width: 20, height: 20)
                .offset(x: 16, y: 8)
        case .concerned, .sweating:
            // A small sweat drop at the side of his head.
            DropShape()
                .fill(Color.cyan.opacity(0.8))
                .frame(width: 6, height: 9)
                .offset(x: 14, y: -8)
        case .sprinting:
            VStack(alignment: .trailing, spacing: 3) {
                Capsule().frame(width: 10, height: 2)
                Capsule().frame(width: 14, height: 2)
                Capsule().frame(width: 8, height: 2)
            }
            .foregroundStyle(.secondary)
            .offset(x: -22, y: 4)
        case .jittery:
            HStack(spacing: 30) {
                Text(verbatim: "〰").rotationEffect(.degrees(90))
                Text(verbatim: "〰").rotationEffect(.degrees(90))
            }
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
        case .calm, .proud, .flexing, .relaxed:
            EmptyView()
        }
    }
}
