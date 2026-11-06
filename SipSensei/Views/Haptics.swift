import SwiftUI

/// `.sensoryFeedback` that respects Settings › Appearance › Haptics (6 Nov 2026).
/// Use `.haptic` instead of `.sensoryFeedback` everywhere in the app.
private struct Haptic<T: Equatable>: ViewModifier {
    @AppStorage(SettingsKey.hapticsEnabled) private var enabled = true
    let feedback: SensoryFeedback
    let trigger: T
    let condition: (T, T) -> Bool

    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { old, new in enabled && condition(old, new) }
    }
}

extension View {
    func haptic<T: Equatable>(_ feedback: SensoryFeedback, trigger: T,
                              condition: @escaping (T, T) -> Bool = { _, _ in true }) -> some View {
        modifier(Haptic(feedback: feedback, trigger: trigger, condition: condition))
    }
}
