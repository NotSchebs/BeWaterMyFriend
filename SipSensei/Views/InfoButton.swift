import SwiftUI

/// A small ⓘ that shows a longer explanation in a popover, so screens can
/// stay short. Nothing on the screen moves when it opens.
struct InfoButton: View {
    let text: LocalizedStringResource
    var accessibilityLabel: LocalizedStringKey = "More information"
    @State private var isShown = false
    // Only top or bottom: left alone, iOS put bubbles near the left edge beside the ⓘ and cut their text.
    @State private var opensBelow = true
    @State private var spot = Spot()
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ text: LocalizedStringResource, accessibilityLabel: LocalizedStringKey = "More information") {
        self.text = text
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        Button {
            // Upper half of the screen → below, else above. (`.scrollView` bounds are nil inside a List.)
            let screenHeight = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.height ?? 0
            opensBelow = spot.midY < screenHeight / 2
            isShown = true
        } label: {
            Image(systemName: "info.circle")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(accessibilityLabel)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { spot.midY = $0 }
        .popover(isPresented: $isShown, arrowEdge: opensBelow ? .top : .bottom) {
            if typeSize.isAccessibilitySize {
                // Very large text doesn't fit a popover: a scrollable sheet instead.
                ScrollView {
                    Text(tidy: text)
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCompactAdaptation(.sheet)
            } else {
                Text(tidy: text)
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 300, alignment: .leading)
                    .padding()
                    .presentationCompactAdaptation(.popover)
            }
        }
    }
}

/// Where the ⓘ is. Not observed, so scrolling never redraws it.
private final class Spot {
    var midY: CGFloat = 0
}

/// A section heading with an ⓘ right after it.
struct InfoHeader: View {
    let title: Text
    let info: LocalizedStringResource

    init(_ title: LocalizedStringKey, info: LocalizedStringResource) {
        self.title = Text(title)
        self.info = info
    }

    init(verbatimTitle title: Text, info: LocalizedStringResource) {
        self.title = title
        self.info = info
    }

    var body: some View {
        HStack(spacing: 6) {
            title
            InfoButton(info)
        }
    }
}

/// Title and value side by side; stacked at accessibility text sizes, so
/// neither breaks in the middle of a word or number.
struct StackedValue: View {
    let title: LocalizedStringKey
    let value: String
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(value).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent(title, value: value)
        }
    }
}

extension Text {
    /// Localized running text with tidier line breaks (`Typesetting`): no line
    /// ending in "I", no lonely last word.
    init(tidy text: LocalizedStringResource) {
        self.init(verbatim: Typesetting.tidy(String(localized: text)))
    }
}
