import StoreKit
import SwiftUI

/// Settings › About › Tip jar (16 Dec 2026). Tips are optional. The screen says what a tip
/// unlocks (Apple guideline 3.1.1): the first one, of any size, gives the drop a coffee cup.
struct TipJarPage: View {
    private var store: PurchaseStore { .shared }
    @State private var working = false
    @State private var message: String?
    @AppStorage(SettingsKey.dropCup) private var dropCup = false

    private let names: [String: LocalizedStringResource] = [
        PremiumProduct.tips[0]: "Small coffee",
        PremiumProduct.tips[1]: "Coffee",
        PremiumProduct.tips[2]: "Big thank-you",
    ]

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    NinjaDrop(progress: 0.8, belt: .white, mood: .calm, animated: false, look: DropLook(hand: .cup))
                        .frame(width: 56, height: 72)
                        .padding(.leading, 30)
                        .accessibilityHidden(true)
                    Text("SipSensei is made by one person. If it helps you, a coffee keeps it going.")
                }
                .padding(.vertical, 4)
            }

            Section {
                if !PremiumAccess.enforced {
                    Text("The tip jar opens together with Premium.")
                        .foregroundStyle(.secondary)
                } else if store.products.isEmpty && !store.productsMissing {
                    ProgressView().frame(maxWidth: .infinity)
                } else if store.productsMissing {
                    Text("The App Store can't be reached right now. Try again later.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(PremiumProduct.tips, id: \.self) { id in
                        Button {
                            tip(id)
                        } label: {
                            LabeledContent {
                                Text(store.products[id]?.displayPrice ?? "")
                            } label: {
                                Text(names[id] ?? "Tip")
                            }
                        }
                    }
                }
            } footer: {
                Text("Optional, and paid once each time. Your first tip, of any size, gives the drop a coffee cup (switch it on or off in Settings › Appearance). Tips unlock nothing else.")
            }

            if let message {
                Section { Text(message) }
            }
        }
        .dojoBackground()
        .navigationTitle("Tip jar")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(working)
        .task {
            guard PremiumAccess.enforced else { return }
            store.start()
            await store.refresh()
        }
    }

    private func tip(_ id: String) {
        Task {
            working = true
            let hadCup = store.entitlements.hasCup
            let outcome = await store.buy(id)
            working = false
            switch outcome {
            case .done:
                if !hadCup { dropCup = true }  // the first tip puts the cup on straight away
                message = hadCup ? String(localized: "Thank you so much!")
                                 : String(localized: "Thank you! The drop has its coffee cup now.")
            case .pending: message = String(localized: "Waiting for approval.")
            case .cancelled: message = nil
            case .failed: message = String(localized: "The tip didn't go through. Try again later.")
            }
        }
    }
}
