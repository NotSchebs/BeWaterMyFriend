import XCTest
@testable import SipSensei

/// What a list of purchases unlocks (16 Dec 2026): Premium, the 14-day trial and the tip's cup.
final class PremiumStatusTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = Date(timeIntervalSince1970: 1_797_000_000)  // Dec 2026

    private func day(_ n: Double) -> Date { start.addingTimeInterval(n * 86_400) }
    private func bought(_ id: String, _ at: Date? = nil, revoked: Bool = false) -> PurchaseRecord {
        PurchaseRecord(productID: id, purchaseDate: at ?? start, revoked: revoked)
    }
    private func status(_ records: [PurchaseRecord], at now: Date) -> PremiumEntitlements {
        PremiumEntitlements(records: records, now: now, calendar: calendar)
    }

    func testNothingBoughtIsFree() {
        let e = status([], at: start)
        XCTAssertEqual(e.status, .free)
        XCTAssertFalse(e.hasPremium)
        XCTAssertFalse(e.trialUsed)
        XCTAssertFalse(e.hasCup)
    }

    func testTrialLastsFourteenDays() {
        let trial = [bought(PremiumProduct.trial)]
        XCTAssertEqual(status(trial, at: start).status, .trial(daysLeft: 14, endsAt: day(14)))
        XCTAssertTrue(status(trial, at: start).hasPremium)
        XCTAssertEqual(status(trial, at: day(13.5)).status, .trial(daysLeft: 1, endsAt: day(14)), "the last day still counts as 1")
        XCTAssertEqual(status(trial, at: day(14)).status, .trialEnded)
        XCTAssertFalse(status(trial, at: day(14)).hasPremium)
        XCTAssertTrue(status(trial, at: day(30)).trialUsed, "it can't be started again")
    }

    func testBuyingDuringOrAfterTheTrialIsPremiumForever() {
        let during = [bought(PremiumProduct.trial), bought(PremiumProduct.premium, day(3))]
        XCTAssertEqual(status(during, at: day(3)).status, .premium)
        XCTAssertEqual(status(during, at: day(400)).status, .premium)
        let after = [bought(PremiumProduct.trial), bought(PremiumProduct.premium, day(20))]
        XCTAssertEqual(status(after, at: day(20)).status, .premium)
    }

    func testRefundLocksAgainWithoutTouchingTheTrial() {
        XCTAssertEqual(status([bought(PremiumProduct.premium, revoked: true)], at: day(1)).status, .free)
        let refundedAfterTrial = [bought(PremiumProduct.trial), bought(PremiumProduct.premium, day(20), revoked: true)]
        XCTAssertEqual(status(refundedAfterTrial, at: day(21)).status, .trialEnded)
    }

    func testAnyTipUnlocksTheCupOnce() {
        for tip in PremiumProduct.tips {
            XCTAssertTrue(status([bought(tip)], at: start).hasCup, tip)
        }
        let many = PremiumProduct.tips.map { bought($0) } + PremiumProduct.tips.map { bought($0) }
        let e = status(many, at: start)
        XCTAssertTrue(e.hasCup)
        XCTAssertEqual(e.status, .free, "tips never unlock Premium")
        XCTAssertEqual(e.tipCount, 6)
    }

    func testRefundedTipsDontCount() {
        XCTAssertFalse(status([bought(PremiumProduct.tips[0], revoked: true)], at: start).hasCup)
    }

    func testUnknownProductsAreIgnored() {
        XCTAssertEqual(status([bought("something.else")], at: start), status([], at: start))
    }
}
