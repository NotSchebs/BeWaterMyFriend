import StoreKit
import StoreKitTest
import XCTest
@testable import SipSensei

/// Real StoreKit transactions against the local test file `SipSensei.storekit` (no account, no money).
/// Purchases are made by the test session: `Product.purchase()` waits for a purchase sheet,
/// which a unit test can't show, so the Buy button itself is checked by hand in the simulator.
@MainActor
final class PurchaseStoreTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("SipSensei.storekit")
        session = try SKTestSession(contentsOf: file)
        session.disableDialogs = true
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session.clearTransactions()
    }

    /// The purchase list updates a moment after a purchase: wait up to 2 s for it.
    private func refresh(_ store: PurchaseStore, until done: (PremiumEntitlements) -> Bool) async {
        for _ in 0..<20 {
            await store.refresh()
            if done(store.entitlements) { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func loadedStore() async -> PurchaseStore {
        let store = PurchaseStore()
        await store.loadProducts()
        await store.refresh()
        return store
    }

    func testAllFiveProductsLoad() async {
        let store = await loadedStore()
        XCTAssertEqual(Set(store.products.keys), Set(PremiumProduct.all))
        XCTAssertFalse(store.productsMissing)
        XCTAssertEqual(store.products[PremiumProduct.premium]?.type, .nonConsumable)
        XCTAssertEqual(store.products[PremiumProduct.tips[0]]?.type, .consumable)
        XCTAssertEqual(store.entitlements, .none)
    }

    func testBuyingPremium() async throws {
        let store = await loadedStore()
        try await session.buyProduct(identifier: PremiumProduct.premium)
        await refresh(store) { $0.status == .premium }
        XCTAssertEqual(store.entitlements.status, .premium)
    }

    func testUnknownProductCantBeBought() async {
        let store = PurchaseStore()  // products not loaded
        let outcome = await store.buy(PremiumProduct.premium)
        XCTAssertEqual(outcome, .failed)
    }

    func testTrialStarts() async throws {
        let store = await loadedStore()
        try await session.buyProduct(identifier: PremiumProduct.trial)
        await refresh(store) { $0.trialUsed }
        guard case .trial(let days, _) = store.entitlements.status else {
            return XCTFail("\(store.entitlements.status)")
        }
        XCTAssertEqual(days, PremiumProduct.trialDays)
    }

    /// A finished tip must still be found later (on a new phone too), or the cup would disappear.
    func testTipIsRememberedAfterItsFinished() async throws {
        try await session.buyProduct(identifier: PremiumProduct.tips[1])
        let later = await loadedStore()
        XCTAssertTrue(later.entitlements.hasCup)
        XCTAssertFalse(later.entitlements.hasPremium)
    }

    func testRefundLocksAgain() async throws {
        let store = await loadedStore()
        try await session.buyProduct(identifier: PremiumProduct.premium)
        await refresh(store) { $0.status == .premium }
        XCTAssertEqual(store.entitlements.status, .premium, "bought before the refund")
        let transaction = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == PremiumProduct.premium })
        try session.refundTransaction(identifier: UInt(transaction.identifier))
        await refresh(store) { $0.status == .free }
        XCTAssertEqual(store.entitlements.status, .free)
    }
}
