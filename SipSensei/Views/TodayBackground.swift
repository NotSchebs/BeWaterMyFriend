import SwiftUI

/// The pattern behind the ring on Today (block 4, 16 Dec 2026): the waves, the waves with
/// small zodiac animals scattered on them (mock-up D, chosen by the user), sakura, or the Golden Dragon.
struct TodayBackgroundView: View {
    var background: TodayBackground
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch background {
        case .waves:
            SeigaihaPattern().opacity(0.05)
        case .zodiac(let animal):
            let tint = Color(hex: animal.tint)
            ZStack {
                SeigaihaPattern(color: tint).opacity(0.09)
                // Faint: the ring, legend and the drop's text sit on top.
                ScatteredGlyphs(glyph: animal.emoji, color: tint.opacity(0.26), spacing: 124)
            }
        case .sakura:
            ZStack {
                SeigaihaPattern(color: Self.pink).opacity(0.08)
                SakuraPetals(color: Self.pink.opacity(0.45))
            }
        case .goldenDragon:
            // Dimmer in dark mode: at full strength the white ring text was hard to read (user, 18 Dec).
            let dim = scheme == .dark ? 0.5 : 1.0
            ZStack {
                LinearGradient(colors: [Self.gold.opacity(0.14 * dim), Self.gold.opacity(0.03 * dim)], startPoint: .top, endPoint: .bottom)
                SeigaihaPattern(color: Self.gold).opacity(0.16 * dim)
                ScatteredGlyphs(glyph: ZodiacAnimal.dragon.emoji, color: Self.gold.opacity(0.45 * dim), spacing: 130, size: 26)
            }
        }
    }

    static let pink = Color(hex: "#E8869E")
    static let gold = Color(hex: "#C9A13B")
}

extension Color {
    /// "#RRGGBB" (the palettes' format); black if it can't be read.
    init(hex: String) {
        let rgb = DrinkPalette.rgb(hex: hex) ?? (0, 0, 0)
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// A one-colour silhouette of a glyph (an emoji animal), scattered over the area.
/// Drawn once in a Canvas: the glyphs go into a layer, then the colour fills only where they are.
private struct ScatteredGlyphs: View {
    var glyph: String
    var color: Color
    var spacing: CGFloat = 104
    var size: CGFloat = 20

    var body: some View {
        Canvas { context, area in
            let resolved = context.resolve(Text(glyph).font(.system(size: size)))
            context.drawLayer { layer in
                var row = 0
                var y = spacing * 0.35
                while y < area.height + size {
                    var x = row.isMultiple(of: 2) ? spacing * 0.3 : spacing * 0.8
                    var column = 0
                    while x < area.width + size {
                        // Every other animal looks the other way.
                        let flip = (row + column).isMultiple(of: 2)
                        layer.drawLayer { one in
                            one.translateBy(x: x, y: y)
                            if flip { one.scaleBy(x: -1, y: 1) }
                            one.draw(resolved, at: .zero)
                        }
                        x += spacing
                        column += 1
                    }
                    y += spacing * 0.62
                    row += 1
                }
                layer.blendMode = .sourceIn
                layer.fill(Path(CGRect(origin: .zero, size: area)), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Five-petal blossoms and loose petals.
private struct SakuraPetals: View {
    var color: Color

    var body: some View {
        Canvas { context, area in
            let spacing: CGFloat = 92
            var row = 0
            var y: CGFloat = 24
            while y < area.height + 20 {
                var x: CGFloat = row.isMultiple(of: 2) ? 22 : 22 + spacing / 2
                var i = row
                while x < area.width + 20 {
                    if i.isMultiple(of: 3) {
                        context.fill(Self.blossom(center: CGPoint(x: x, y: y), radius: 9), with: .color(color))
                    } else {
                        context.fill(Self.petal(at: CGPoint(x: x, y: y), length: 9, angle: Double(i) * 0.9), with: .color(color))
                    }
                    x += spacing
                    i += 1
                }
                y += spacing * 0.6
                row += 1
            }
        }
        .accessibilityHidden(true)
    }

    private static func petal(at center: CGPoint, length: CGFloat, angle: Double) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.5, y: -length * 0.55))
        // The small notch at the tip of a cherry petal.
        p.addLine(to: CGPoint(x: length * 0.86, y: length * 0.06))
        p.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.5, y: length * 0.55))
        return p.applying(CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
    }

    private static func blossom(center: CGPoint, radius: CGFloat) -> Path {
        var p = Path()
        for k in 0..<5 {
            p.addPath(petal(at: center, length: radius, angle: Double(k) * 2 * .pi / 5 - .pi / 2))
        }
        return p
    }
}
