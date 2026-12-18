import Foundation
import Observation
import StoreKit

/// The only file that talks to the App Store (StoreKit 2, 16 Dec 2026). It turns Apple's
/// signed transactions into `PurchaseRecord`s; what they unlock is decided in
/// `PremiumEntitlements` (pure, tested). Works offline: StoreKit keeps what was bought.
///
/// Apple documentation:
/// https://developer.apple.com/documentation/storekit/transaction/all
/// https://developer.apple.com/documentation/storekit/transaction/updates
/// https://developer.apple.com/documentation/storekit/product/purchase(options:)
/// https://developer.apple.com/documentation/bundleresources/information-property-list/skincludeconsumableinapppurchasehistory
@MainActor @Observable
final class PurchaseStore {
    static let shared = PurchaseStore()

    private(set) var entitlements = PremiumEntitlements.none
    /// True once purchases have been read: before that "free" only means "not known yet",
    /// so nothing is taken away on that basis (`PremiumFallback`).
    private(set) var loaded = false
    private(set) var products: [String: Product] = [:]
    /// The App Store couldn't be reached or has no products yet (before they're set up in App Store Connect).
    private(set) var productsMissing = false

    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored var now: () -> Date = { .now }

    enum Outcome: Equatable { case done, pending, cancelled, failed }

    /// Safe to call more than once: listens for purchases made elsewhere (another device,
    /// Family Sharing, Ask to Buy, refunds) and loads products and purchases once.
    func start() {
        guard listener == nil else { return }
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await loadProducts()
            await refresh()
        }
    }

    func loadProducts() async {
        let list = (try? await Product.products(for: PremiumProduct.all)) ?? []
        products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        productsMissing = list.isEmpty
    }

    /// Reads every purchase again. Also called when the app comes back, so the trial's days count down.
    /// `justBought`: the App Store's list can lag a moment behind a purchase, so the
    /// transaction the purchase returned is counted even if the list doesn't have it yet.
    func refresh(justBought: Transaction? = nil) async {
        var records: [PurchaseRecord] = []
        var seen: Set<UInt64> = []
        // Includes finished tips thanks to SKIncludeConsumableInAppPurchaseHistory (Info.plist).
        for await result in Transaction.all {
            guard case .verified(let t) = result else { continue }  // unsigned or tampered: ignored
            seen.insert(t.id)
            records.append(PurchaseRecord(productID: t.productID, purchaseDate: t.purchaseDate,
                                          revoked: t.revocationDate != nil))
        }
        if let t = justBought, !seen.contains(t.id) {
            records.append(PurchaseRecord(productID: t.productID, purchaseDate: t.purchaseDate, revoked: t.revocationDate != nil))
        }
        entitlements = PremiumEntitlements(records: records, now: now(), calendar: .current)
        loaded = true
    }

    func buy(_ id: String) async -> Outcome {
        guard let product = products[id] else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh(justBought: transaction)
                return .done
            case .success(.unverified):
                return .failed
            case .pending:
                return .pending  // Ask to Buy: arrives later through `Transaction.updates`
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Restore purchases: asks the App Store to sync (it may ask the user to sign in).
    func restore() async {
        try? await AppStore.sync()
        await refresh()
    }
}
