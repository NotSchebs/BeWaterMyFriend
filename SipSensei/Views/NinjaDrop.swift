import SwiftUI

/// A water drop in a ninja mask. It fills with today's drinks in their colours,
/// grows as it fills, shows its belt in the headband tails, and reacts to its mood.
///
/// All motion uses repeating SwiftUI animations, which Core Animation runs
/// without re-drawing the view. (An earlier version redrew everything 30 times
/// a second and used a full CPU core.)
struct NinjaDrop: View {
    var progress: Double
    var belt: Belt
    /// Coloured bands; `nil` shows a single water band at `progress`.
    var layers: [FillLayer]? = nil
    var mood: CompanionMood = .calm
    var prestige: Int = 0
    /// Increases with every logged drink: a short squash-and-stretch "gulp".
    var reaction: Int = 0
    /// Off for small static drops (History, Stats): no repeating motion, no CPU.
    var animated: Bool = true
    /// A face for the Stats cards' poses; `.auto` follows the mood and progress.
    var face: Face = .auto

    /// What it wears (block 4, 16 Dec 2026; the cup since 0.5), already checked against unlocks.
    /// The hand item is held by an arm on the left; never on the strong pose, which needs both arms.
    var look = DropLook()

    private var holding: HandItem { mood == .strong ? .none : look.hand }

    enum Face { case auto, asleep, worried, proud }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Flips once when the view appears; every repeating animation runs off it.
    @State private var moving = false
    /// Caffeine jitter: 5 seconds, twice a minute.
    @State private var jittering = false

    private var animate: Bool { animated && moving && !reduceMotion }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                if jittering { speedLines(w: w, h: h) }
                if mood == .strong { arms(w: w, h: h) }
                else if holding != .none { handArm(holding, w: w, h: h) }
                tails(w: w, h: h)
                if look.suit { Nunchaku().frame(width: w * 0.42, height: h * 0.5).position(x: w * 1.02, y: h * 0.8) }

                DropShape().fill(look.suit ? DropOutfit.suitYellow : Dojo.card)
                fill(w: w, h: h)
                    .clipShape(DropShape())
                if look.suit { DropOutfit.suitStripes(w: w, h: h).clipShape(DropShape()) }
                // Under the outline, so the band sits on the body like cloth.
                if look.plate { DropOutfit.plate(w: w, h: h) }
                DropShape().stroke(Dojo.ink, lineWidth: max(w * 0.045, 1.5))

                if mood == .tipsy || mood == .drunk {
                    // Rosy cheeks under the mask.
                    let blush = Color.pink.opacity(mood == .drunk ? 0.85 : 0.55)
                    HStack(spacing: w * 0.34) {
                        Ellipse().fill(blush)
                        Ellipse().fill(blush)
                    }
                    .frame(width: w * 0.7, height: h * 0.06)
                    .offset(y: h * 0.27)
                }

                // Mask band in the belt's colour, with eyes.
                BeltPattern(belt: belt)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(belt.metalColor ?? Color.black.opacity(belt.isLight ? 0.35 : 0),
                                              lineWidth: belt.metalColor == nil ? 1 : 2))
                    .frame(width: w * 0.92, height: h * 0.17)
                    .offset(y: h * 0.12)
                HStack(spacing: w * 0.16) {
                    Eye(style: eyeStyle, color: belt.eyeColor)
                    Eye(style: eyeStyle, mirrored: true, color: belt.eyeColor)
                }
                .frame(width: w * 0.52, height: h * 0.075)
                .offset(y: h * 0.12)

                if mood == .charged { sparks(w: w, h: h) }
                if look.hat { DropOutfit.strawHat(w: w, h: h) }
                if prestige > 0 { PrestigeStamp(level: prestige).frame(width: w * 0.28, height: w * 0.28).offset(x: w * 0.2, y: -h * 0.4) }
            }
            .frame(width: w, height: h)
            // Sway when tipsy or drunk.
            .rotationEffect(.degrees(animate ? swayAngle : -swayAngle), anchor: .bottom)
            .animation(swayAngle == 0 ? .default : .easeInOut(duration: mood == .drunk ? 1.1 : 1.8).repeatForever(),
                       value: animate)
            // Drunk wobble sideways; caffeine jitter during bursts.
            .offset(x: wobble(w: w))
            .animation(jittering ? .linear(duration: 0.05).repeatForever()
                       : (mood == .drunk ? .easeInOut(duration: 1.5).repeatForever() : .default),
                       value: animate)
        }
        .scaleEffect(DojoProgress.companionScale(progress: progress), anchor: .bottom)
        .animation(.spring(duration: 0.6, bounce: 0.4), value: progress)
        // Gulp: runs once per logged drink, nothing in between.
        .keyframeAnimator(initialValue: 1.0, trigger: reaction) { content, stretch in
            content.scaleEffect(x: 2 - stretch, y: stretch, anchor: .bottom)
        } keyframes: { _ in
            KeyframeTrack {
                SpringKeyframe(0.82, duration: 0.14)
                SpringKeyframe(1.14, duration: 0.18)
                SpringKeyframe(1.0, duration: 0.45, spring: .bouncy)
            }
        }
        .accessibilityHidden(true)
        // Every mood change (and each jitter burst) restarts all movements from
        // scratch: the drop is rebuilt (.id) and the trigger flips again.
        // Without this, a new mood's movement never started and the previous
        // one kept repeating, so moods mixed (bug found 27 Oct).
        .id(animationKey)
        // One run loop later: starting a repeating animation while a sheet or
        // pushed screen is still laying out repeats that layout move too.
        .onAppear { Task { @MainActor in moving = true } }
        .onChange(of: animationKey) {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { moving = false }
            Task { @MainActor in moving = true }
        }
        .task(id: mood) {
            // Check twice a second whether a jitter burst is on; cheap, and only while hyper.
            guard mood == .hyper, animated, !reduceMotion else { jittering = false; return }
            while !Task.isCancelled {
                let burst = CompanionLogic.isJitterBurst(at: .now)
                if burst != jittering { jittering = burst }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private var animationKey: String { "\(mood)-\(jittering)" }

    private var swayAngle: Double {
        switch mood {
        case .tipsy: 9
        case .drunk: 16
        default: 0
        }
    }

    private func wobble(w: Double) -> Double {
        if jittering { return (animate ? 1 : -1) * w * 0.025 }
        if mood == .drunk { return (animate ? 1 : -1) * w * 0.05 }
        return 0
    }

    private var eyeStyle: Eye.Style {
        switch face {
        case .asleep: return .closed
        case .worried: return .worried
        case .proud: return .happy
        case .auto: break
        }
        return switch mood {
        case .hyper: .wide
        case .tipsy: .sleepy
        case .drunk: .dizzy
        // Happy with a full goal, and with the coffee cup (user, 16 Dec 2026).
        default: progress >= 1 || holding != .none ? .happy : .focused
        }
    }

    /// Stacked coloured bands with a moving wave on top. The wave is a wide strip
    /// that slides sideways forever (Core Animation), so nothing is redrawn.
    @ViewBuilder
    private func fill(w: Double, h: Double) -> some View {
        let bands = layers ?? (progress > 0 ? [FillLayer(tint: .water, fraction: min(progress, 1))] : [])
        let total = min(bands.reduce(0) { $0 + $1.fraction }, 1)
        ZStack(alignment: .topLeading) {
            ForEach(Array(bands.enumerated()), id: \.offset) { index, band in
                let bottom = bands.prefix(index).reduce(0) { $0 + $1.fraction }
                FillBand(from: bottom, to: min(bottom + band.fraction, 1), phase: 0, wavy: false)
                    .fill(band.tint.color.gradient)
            }
            if let top = bands.last, total > 0, total < 1 {
                WaveCrest()
                    .fill(top.tint.color)
                    .frame(width: w * 2, height: h * 0.05)
                    .offset(x: animate ? -w : 0, y: h * (1 - total) - h * 0.05 + 0.5)
                    .animation(.linear(duration: 2.5).repeatForever(autoreverses: false), value: animate)
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }

    private func tails(w: Double, h: Double) -> some View {
        ForEach(0..<2) { i in
            Capsule()
                .fill(i == 0 ? belt.color : belt.secondaryColor)
                .overlay(alignment: .trailing) {
                    if let metal = belt.metalColor {
                        Capsule().fill(metal).frame(width: w * 0.1)
                    }
                }
                .overlay(Capsule().stroke(Color.black.opacity(belt == .white ? 0.35 : 0), lineWidth: 1))
                .frame(width: w * 0.36, height: h * 0.075)
                .rotationEffect(.degrees(Double(i == 0 ? 18 : 40) + (animate ? 6 : -6)), anchor: .leading)
                .animation(.easeInOut(duration: i == 0 ? 1.3 : 1.6).repeatForever(), value: animate)
                .offset(x: w * 0.62, y: h * 0.12)
        }
    }

    /// Little flexing arms for protein.
    private func arms(w: Double, h: Double) -> some View {
        ForEach([-1.0, 1.0], id: \.self) { side in
            ZStack(alignment: .top) {
                Capsule().fill(Dojo.water).frame(width: w * 0.14, height: h * 0.26)
                Circle().fill(Dojo.water).frame(width: w * 0.2, height: w * 0.2).offset(y: -h * 0.03)
            }
            .overlay(Capsule().stroke(Dojo.ink, lineWidth: 1.2).frame(width: w * 0.14, height: h * 0.26))
            .rotationEffect(.degrees(side * (animate ? 47 : 23)), anchor: .bottom)
            .animation(.easeInOut(duration: 0.7).repeatForever(), value: animate)
            .offset(x: side * w * 0.5, y: h * 0.18)
        }
    }

    /// One arm out to the left (the tails are on the right) holding the cup, the orb or the stick.
    private func handArm(_ item: HandItem, w: Double, h: Double) -> some View {
        // Drawn as a line from the body to the hand, so the hand always sits at the arm's end.
        let shoulder = CGPoint(x: w * 0.12, y: h * 0.7)
        let hand = CGPoint(x: -w * 0.12, y: h * 0.56)
        let arm = Path { p in p.move(to: shoulder); p.addLine(to: hand) }
        return ZStack {
            arm.stroke(Dojo.ink, style: StrokeStyle(lineWidth: w * 0.14 + 2.4, lineCap: .round))
            arm.stroke(Dojo.water, style: StrokeStyle(lineWidth: w * 0.14, lineCap: .round))
            switch item {
            case .cup:
                CoffeeCup(steaming: animate)
                    .frame(width: w * 0.46, height: w * 0.46)
                    .position(x: -w * 0.3, y: h * 0.47)
            case .orb:
                StarOrb().frame(width: w * 0.36, height: w * 0.36).position(x: -w * 0.2, y: h * 0.44)
            case .stick:
                BambooStick().frame(width: w * 0.12, height: h * 0.9)
                    .rotationEffect(.degrees(-12))
                    .position(x: -w * 0.14, y: h * 0.5)
            case .none:
                EmptyView()
            }
            Circle().fill(Dojo.water)
                .overlay(Circle().stroke(Dojo.ink, lineWidth: 1.2))
                .frame(width: w * 0.17, height: w * 0.17)
                .position(hand)
        }
        .frame(width: w, height: h)
        .accessibilityHidden(true)
    }

    private func speedLines(w: Double, h: Double) -> some View {
        ForEach(0..<3) { i in
            Capsule()
                .fill(Dojo.ink.opacity(0.35))
                .frame(width: w * (0.18 + 0.06 * Double(i % 2)), height: 2)
                .offset(x: -w * 0.62 + (animate ? 3 : -3), y: h * (0.0 + 0.12 * Double(i)))
                .animation(.linear(duration: 0.12).repeatForever(), value: animate)
        }
    }

    private func sparks(w: Double, h: Double) -> some View {
        ForEach(0..<3) { i in
            let angle = Double(i) * 2.1 + 0.6
            Image(systemName: "bolt.fill")
                .font(.system(size: w * 0.18))
                .foregroundStyle(.yellow)
                .opacity(animate ? 1 : 0.3)
                .animation(.easeInOut(duration: 0.6 + Double(i) * 0.2).repeatForever(), value: animate)
                .offset(x: cos(angle) * w * 0.62, y: sin(angle) * h * 0.42 - h * 0.05)
        }
    }
}

/// One wavelength repeated twice across the width, so sliding it left by half
/// its width loops seamlessly.
nonisolated struct WaveCrest: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let steps = 48
        for step in 0...steps {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            let y = rect.midY + sin(Double(step) / Double(steps) * .pi * 4) * rect.height / 2
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct Eye: View {
    enum Style { case focused, happy, wide, sleepy, dizzy, closed, worried }
    var style: Style
    var mirrored = false
    var color: Color = .white

    var body: some View {
        switch style {
        case .happy:
            HappyEyeShape()
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        case .wide:
            Circle().fill(color).scaleEffect(1.5)
        case .sleepy:
            Capsule().fill(color).scaleEffect(x: 1, y: 0.35).offset(y: 2)
        case .dizzy:
            // × eyes
            ZStack {
                Capsule().fill(color).frame(height: 2.5).rotationEffect(.degrees(40))
                Capsule().fill(color).frame(height: 2.5).rotationEffect(.degrees(-40))
            }
            .scaleEffect(0.8)
        case .focused:
            Capsule()
                .fill(color)
                .rotationEffect(.degrees(mirrored ? -10 : 10))
        case .closed:
            // Asleep: a thin line.
            Capsule().fill(color).scaleEffect(x: 1, y: 0.18).offset(y: 2)
        case .worried:
            // Inner ends raised, the opposite of the focused slant.
            Capsule()
                .fill(color)
                .scaleEffect(x: 1, y: 0.7)
                .rotationEffect(.degrees(mirrored ? 16 : -16))
        }
    }
}

private nonisolated struct HappyEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height))
        return p
    }
}

/// Teardrop: a point at the top and a round bottom.
nonisolated struct DropShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let r = w / 2
        let center = CGPoint(x: rect.midX, y: rect.maxY - r)
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.maxX, y: center.y),
                   control1: CGPoint(x: rect.midX + w * 0.08, y: rect.minY + h * 0.2),
                   control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.4))
        p.addArc(center: center, radius: r, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                   control1: CGPoint(x: rect.minX, y: rect.minY + h * 0.4),
                   control2: CGPoint(x: rect.midX - w * 0.08, y: rect.minY + h * 0.2))
        p.closeSubpath()
        return p
    }
}

/// A horizontal band of liquid from `from` to `to` (0 = bottom, 1 = top),
/// optionally with a wave on top.
nonisolated struct FillBand: Shape {
    var from: Double
    var to: Double
    var phase: Double
    var wavy: Bool

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { from = newValue.first; to = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard to > from else { return Path() }
        let bottom = rect.maxY - rect.height * from
        let surface = rect.maxY - rect.height * to
        let amplitude = wavy && to < 1 ? rect.height * 0.025 : 0
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: bottom))
        p.addLine(to: CGPoint(x: rect.minX, y: surface))
        let steps = 24
        for step in 0...steps {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            let y = surface + sin(phase + Double(step) / Double(steps) * .pi * 2) * amplitude
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: bottom))
        p.closeSubpath()
        return p
    }
}

extension DrinkTint {
    /// From the palette in use, see `PaletteStore`.
    var color: Color { PaletteStore.shared.colors[self] ?? Dojo.water }
    /// For icons: the same colour, adjusted where it would be too faint (see `PaletteStore.iconColors`).
    var iconColor: Color { PaletteStore.shared.iconColors[self] ?? Dojo.ink }
}

#Preview("Moods") {
    let layers = [FillLayer(tint: .water, fraction: 0.3), FillLayer(tint: .coffee, fraction: 0.15),
                  FillLayer(tint: .beer, fraction: 0.2)]
    VStack(spacing: 30) {
        HStack(spacing: 34) {
            NinjaDrop(progress: 0.65, belt: .white, layers: layers, mood: .calm).frame(width: 64, height: 84)
            NinjaDrop(progress: 0.65, belt: .green, layers: layers, mood: .hyper).frame(width: 64, height: 84)
            NinjaDrop(progress: 0.65, belt: .black, layers: layers, mood: .tipsy).frame(width: 64, height: 84)
            NinjaDrop(progress: 0.65, belt: .dan8, layers: layers, mood: .drunk).frame(width: 64, height: 84)
        }
        HStack(spacing: 34) {
            NinjaDrop(progress: 1, belt: .dan3, mood: .strong).frame(width: 64, height: 84)
            NinjaDrop(progress: 1, belt: .dan7, mood: .charged).frame(width: 64, height: 84)
            NinjaDrop(progress: 1, belt: .dan10, prestige: 2).frame(width: 64, height: 84)
        }
    }
    .padding(40)
}

/// A mug with a coffee top and steam, drawn in the drop's ink so it reads in both themes.
struct CoffeeCup: View {
    var steaming: Bool

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            let line = max(s * 0.07, 1.2)
            ZStack {
                // Handle on the left, away from the drop.
                Circle()
                    .stroke(Dojo.ink, lineWidth: line)
                    .frame(width: s * 0.3, height: s * 0.3)
                    .offset(x: -s * 0.3, y: s * 0.12)
                UnevenRoundedRectangle(bottomLeadingRadius: s * 0.16, bottomTrailingRadius: s * 0.16)
                    .fill(Dojo.card)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Color(red: 0.45, green: 0.29, blue: 0.18)).frame(height: s * 0.1)
                    }
                    .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: s * 0.16, bottomTrailingRadius: s * 0.16))
                    .overlay(UnevenRoundedRectangle(bottomLeadingRadius: s * 0.16, bottomTrailingRadius: s * 0.16)
                        .stroke(Dojo.ink, lineWidth: line))
                    .frame(width: s * 0.56, height: s * 0.5)
                    .offset(y: s * 0.12)
                ForEach(0..<2) { i in
                    Capsule()
                        .fill(Dojo.ink.opacity(steaming ? 0.15 : 0.4))
                        .frame(width: line, height: s * 0.24)
                        .offset(x: s * (i == 0 ? -0.1 : 0.1), y: -s * (steaming ? 0.34 : 0.27))
                        .animation(.easeInOut(duration: 1.6).repeatForever().delay(Double(i) * 0.5), value: steaming)
                }
            }
            .frame(width: s, height: s)
        }
    }
}

/// Block 4 looks (16 Dec 2026). Homages without names or logos: a straw hat with a red band,
/// a forehead plate with our own drop mark, an orange orb with red stars, a yellow suit.
enum DropOutfit {
    static let suitYellow = Color(red: 0.98, green: 0.80, blue: 0.13)
    private static let straw = Color(red: 0.91, green: 0.77, blue: 0.42)
    private static let red = Color(red: 0.78, green: 0.17, blue: 0.15)

    static func strawHat(w: Double, h: Double) -> some View {
        let line = max(w * 0.035, 1.2)
        return ZStack {
            Ellipse().fill(straw).overlay(Ellipse().stroke(Dojo.ink, lineWidth: line))
                .frame(width: w * 1.08, height: h * 0.13)
                .position(x: w * 0.5, y: h * 0.27)
            UnevenRoundedRectangle(topLeadingRadius: w * 0.3, bottomLeadingRadius: w * 0.04,
                                   bottomTrailingRadius: w * 0.04, topTrailingRadius: w * 0.3)
                .fill(straw)
                .overlay(alignment: .bottom) { Rectangle().fill(red).frame(height: h * 0.055).padding(.bottom, h * 0.012) }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: w * 0.3, bottomLeadingRadius: w * 0.04,
                                                  bottomTrailingRadius: w * 0.04, topTrailingRadius: w * 0.3))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: w * 0.3, bottomLeadingRadius: w * 0.04,
                                                bottomTrailingRadius: w * 0.04, topTrailingRadius: w * 0.3)
                    .stroke(Dojo.ink, lineWidth: line))
                // Tall enough to cover the drop's tip.
                .frame(width: w * 0.6, height: h * 0.27)
                .position(x: w * 0.5, y: h * 0.125)
        }
        .frame(width: w, height: h)
    }

    /// A second band higher up: red cloth (the dropped scarf's look), a metal plate with our
    /// drop mark, and two ends hanging on the left (option C of four, user 16 Dec 2026).
    static func plate(w: Double, h: Double, cloth: Color = clothRed, metal: Bool = true, tails: Bool = true) -> some View {
        let line = max(w * 0.03, 1)
        return ZStack {
            if tails {
                // Two cloth ends hanging on the left (the mask's tails are on the right).
                ForEach(0..<2) { i in
                    Capsule().fill(cloth).overlay(Capsule().stroke(Dojo.ink, lineWidth: line))
                        .frame(width: w * 0.12, height: h * (i == 0 ? 0.26 : 0.2))
                        .rotationEffect(.degrees(i == 0 ? 28 : 52), anchor: .top)
                        .position(x: w * 0.12, y: h * (0.44 + (i == 0 ? 0.13 : 0.1)))
                }
            }
            Rectangle().fill(cloth)
                .frame(width: w, height: h * 0.075)
                .position(x: w * 0.5, y: h * 0.44)
                .mask(DropShape())
            if metal {
                RoundedRectangle(cornerRadius: w * 0.04)
                    .fill(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.65)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: w * 0.04).stroke(Dojo.ink, lineWidth: max(w * 0.025, 1)))
                    .overlay(DropShape().stroke(Color(white: 0.35), lineWidth: max(w * 0.02, 0.8)).frame(width: w * 0.08, height: h * 0.075))
                    .frame(width: w * 0.36, height: h * 0.11)
                    .position(x: w * 0.5, y: h * 0.44)
            } else {
                // A knot instead of the plate.
                Circle().fill(cloth).overlay(Circle().stroke(Dojo.ink, lineWidth: line))
                    .frame(width: w * 0.13, height: w * 0.13)
                    .position(x: w * 0.2, y: h * 0.44)
            }
        }
        .frame(width: w, height: h)
    }

    static let clothRed = Color(red: 0.78, green: 0.17, blue: 0.15)

    /// Yellow side panels with a black stripe each, over the water, so the suit shows at any fill.
    static func suitStripes(w: Double, h: Double) -> some View {
        ZStack {
            ForEach([0.09, 0.91], id: \.self) { x in
                Rectangle().fill(suitYellow).frame(width: w * 0.22, height: h).position(x: w * x, y: h * 0.62)
                Rectangle().fill(Color.black).frame(width: w * 0.07, height: h).position(x: w * (x < 0.5 ? x + 0.04 : x - 0.04), y: h * 0.62)
            }
        }
        .frame(width: w, height: h)
    }
}

/// An orange orb with four red stars, held in the hand.
struct StarOrb: View {
    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.8, blue: 0.35), Color(red: 0.95, green: 0.5, blue: 0.08)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: s * 0.6))
                ForEach(0..<4) { i in
                    Image(systemName: "star.fill")
                        .font(.system(size: s * 0.2))
                        .foregroundStyle(Color(red: 0.8, green: 0.1, blue: 0.08))
                        .offset(x: [-0.13, 0.13, -0.13, 0.13][i] * s, y: [-0.12, -0.12, 0.13, 0.13][i] * s)
                }
                Circle().fill(Color.white.opacity(0.7)).frame(width: s * 0.14, height: s * 0.1).offset(x: -s * 0.2, y: -s * 0.25)
                Circle().stroke(Dojo.ink, lineWidth: max(s * 0.06, 1))
            }
            .frame(width: s, height: s)
        }
    }
}

/// A green bamboo stick with joints.
struct BambooStick: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Capsule().fill(LinearGradient(colors: [Color(red: 0.55, green: 0.75, blue: 0.3), Color(red: 0.35, green: 0.55, blue: 0.18)],
                                              startPoint: .leading, endPoint: .trailing))
                ForEach(1..<4) { i in
                    Rectangle().fill(Color(red: 0.25, green: 0.4, blue: 0.12)).frame(height: max(w * 0.18, 1))
                        .offset(y: h * (Double(i) / 4 - 0.5))
                }
                Capsule().stroke(Dojo.ink, lineWidth: max(w * 0.12, 1))
            }
        }
    }
}

/// Two short sticks on a chain, hanging at the side (with the suit).
struct Nunchaku: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let stick = Capsule().fill(Color(red: 0.45, green: 0.27, blue: 0.12))
                .overlay(Capsule().stroke(Dojo.ink, lineWidth: max(w * 0.05, 1)))
            ZStack {
                stick.frame(width: w * 0.22, height: h * 0.42).rotationEffect(.degrees(-15)).position(x: w * 0.35, y: h * 0.24)
                Path { p in p.move(to: CGPoint(x: w * 0.4, y: h * 0.45)); p.addQuadCurve(to: CGPoint(x: w * 0.6, y: h * 0.55), control: CGPoint(x: w * 0.62, y: h * 0.42)) }
                    .stroke(Color.gray, style: StrokeStyle(lineWidth: max(w * 0.06, 1), dash: [2, 1.5]))
                stick.frame(width: w * 0.22, height: h * 0.42).rotationEffect(.degrees(20)).position(x: w * 0.62, y: h * 0.76)
            }
        }
    }
}
