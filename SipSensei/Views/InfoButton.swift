import SwiftUI

/// A small ⓘ that shows a longer explanation in a popover, so screens can
/// stay short. Nothing on the screen moves when it opens.
struct InfoButton: View {
    let text: Text
    var accessibilityLabel: LocalizedStringKey = "More information"
    @State private var isShown = false
    @ScaledMetric(relativeTo: .footnote) private var width: CGFloat = 300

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
            text
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: width, alignment: .leading)
                .padding()
                .presentationCompactAdaptation(.popover)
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
