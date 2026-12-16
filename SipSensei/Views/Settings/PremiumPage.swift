import StoreKit
import SwiftUI

/// Settings › Premium (16 Dec 2026). Calm: it only lists what exists, says plainly that it's a
/// one-time purchase and not a subscription, and never shows up uninvited.
struct PremiumPage: View {
    private var store: PurchaseStore { .shared }
    @State private var working = false
    @State private var message: String?

    /// Only what's built: Apple doesn't allow selling features that don't exist yet (guideline 2.3.1).
    private let included: [(symbol: String, text: LocalizedStringResource)] = [
        ("figure.run", "Training & weather: how workouts and heat change what you drink"),
        ("arrow.left.arrow.right", "Compare: this period against the one before, with nutrients"),
        ("banknote", "Money: prices on drinks, what you spend and save"),
        ("bed.double.fill", "Sleep & drinking: your nights next to caffeine and alcohol"),
        ("chart.line.uptrend.xyaxis", "Habits: how they change over 8 weeks"),
    ]

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Everything you need to drink enough is free, and stays free.")
                        .font(.headline)
                    Text("Premium adds long-term stats and extras for people who want to look deeper.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                if let status = statusLine {
                    Label(status, systemImage: store.entitlements.status == .premium ? "checkmark.seal.fill" : "clock")
                        .accessibilityIdentifier("premiumStatus")
                }
            }

            Section("What Premium adds") {
                ForEach(included, id: \.symbol) { item in
                    Label { Text(item.text) } icon: { Image(systemName: item.symbol) }
                }
            }

            if store.entitlements.status != .premium {
                Section {
                    buttons
                } footer: {
                    Text(footer)
                        .accessibilityIdentifier("premiumNotSubscription")
                }
            }

            if let message {
                Section { Text(message).foregroundStyle(.secondary) }
            }
        }
        .dojoBackground()
        .navigationTitle("Premium")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(working)
        .task {
            guard PremiumAccess.enforced else { return }
            store.start()
            await store.refresh()
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if !PremiumAccess.enforced {
            Text("Premium isn't on sale yet. Everything is unlocked while the app is being tested.")
                .foregroundStyle(.secondary)
        } else if store.products.isEmpty && !store.productsMissing {
            ProgressView().frame(maxWidth: .infinity)  // asking the App Store
        } else if store.productsMissing {
            Text("The App Store can't be reached right now. Try again later.")
                .foregroundStyle(.secondary)
        } else {
            Button {
                buy(PremiumProduct.premium)
            } label: {
                Label("Buy Premium for \(price)", systemImage: "lock.open.fill")
                    .font(.headline)
            }
            .accessibilityIdentifier("buyPremium")
            if !store.entitlements.trialUsed {
                Button {
                    buy(PremiumProduct.trial)
                } label: {
                    Label("Try it free for \(PremiumProduct.trialDays) days", systemImage: "gift")
                }
                .accessibilityIdentifier("startTrial")
            }
            Button("Restore purchases") {
                Task {
                    working = true
                    await store.restore()
                    working = false
                    message = store.entitlements.hasPremium ? String(localized: "Premium is back.")
                                                            : String(localized: "No Premium purchase found for this Apple Account.")
                }
            }
        }
    }

    private var price: String {
        store.products[PremiumProduct.premium]?.displayPrice ?? "CHF 4.90"
    }

    private var footer: String {
        String(localized: "One-time purchase, not a subscription: you pay once and keep it, on all your devices with the same Apple Account and through Family Sharing. The free trial lasts \(PremiumProduct.trialDays) days and then simply ends; nothing is charged. Nothing you saved is ever deleted.")
    }

    private var statusLine: String? {
        guard PremiumAccess.enforced else { return nil }
        switch store.entitlements.status {
        case .premium: return String(localized: "Premium is unlocked. Thank you!")
        case .trial(let days, _): return String(localized: "Premium trial: \(days) days left")
        case .trialEnded: return String(localized: "Your trial has ended. Everything you saved is still here.")
        case .free: return nil
        }
    }

    private func buy(_ id: String) {
        Task {
            working = true
            let outcome = await store.buy(id)
            working = false
            switch outcome {
            case .done: message = nil
            case .pending: message = String(localized: "Waiting for approval. Premium unlocks as soon as it's approved.")
            case .cancelled: message = nil
            case .failed: message = String(localized: "The purchase didn't go through. Try again later.")
            }
        }
    }
}

/// A locked row: tapping it opens the Premium page. Used everywhere something is locked,
/// so every lock behaves the same.
struct PremiumLink: View {
    let title: LocalizedStringKey
    @State private var showPage = false

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Button { showPage = true } label: {
            Label(title, systemImage: "lock.fill")
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityHint("Opens Premium")
        .sheet(isPresented: $showPage) {
            NavigationStack {
                PremiumPage()
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showPage = false } } }
            }
        }
    }
}

extension View {
    /// A locked Premium card: its real contents blurred, with a button to the Premium page on top.
    @ViewBuilder
    func premiumPreview(_ isPremium: Bool) -> some View {
        if isPremium && !PremiumAccess.isUnlocked(.stats) {
            self.blur(radius: 6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    PremiumLink("Part of Premium")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: .capsule)
                }
        } else {
            self
        }
    }
}
