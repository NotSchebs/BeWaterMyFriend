import SwiftUI

/// A small ⓘ that shows a longer explanation in a popover, so screens can
/// stay short. Nothing on the screen moves when it opens.
struct InfoButton: View {
    let text: Text
    var accessibilityLabel: LocalizedStringKey = "More information"
    @State private var isShown = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ text: Text, accessibilityLabel: LocalizedStringKey = "More information") {
        self.text = text
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        Button {
            isShown = true
        } label: {
            Image(systemName: "info.circle")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(accessibilityLabel)
        .popover(isPresented: $isShown) {
            if typeSize.isAccessibilitySize {
                // Very large text doesn't fit a popover: a scrollable sheet instead.
                ScrollView {
                    text
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCompactAdaptation(.sheet)
            } else {
                text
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

/// A section heading with an ⓘ right after it.
struct InfoHeader: View {
    let title: Text
    let info: Text

    init(_ title: LocalizedStringKey, info: Text) {
        self.title = Text(title)
        self.info = info
    }

    init(verbatimTitle title: Text, info: Text) {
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
