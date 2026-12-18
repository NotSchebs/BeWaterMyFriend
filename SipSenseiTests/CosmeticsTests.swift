import XCTest
@testable import SipSensei

final class CosmeticsTests: XCTestCase {
    func testZodiacOrderEndsWithTheDragonAtAYear() {
        XCTAssertEqual(ZodiacAnimal.allCases.map(\.streakDays), [3, 7, 14, 21, 30, 45, 60, 90, 120, 180, 270, 365])
        XCTAssertEqual(ZodiacAnimal.allCases.last, .dragon)
        XCTAssertEqual(ZodiacAnimal.dragon.streakDays, 365)
    }

    func testZodiacUnlocksByBestStreak() {
        XCTAssertEqual(CosmeticUnlocks(bestStreak: 2).zodiac, [])
        XCTAssertEqual(CosmeticUnlocks(bestStreak: 3).zodiac, [.rat])
        XCTAssertEqual(CosmeticUnlocks(bestStreak: 29).zodiac, [.rat, .ox, .tiger, .rabbit])
        XCTAssertEqual(CosmeticUnlocks(bestStreak: 364).zodiac.count, 11)
        XCTAssertEqual(CosmeticUnlocks(bestStreak: 365).zodiac.count, 12)
    }

    func testBackgroundsRoundTripAndUnknownFallsBackToWaves() {
        for background in TodayBackground.all {
            XCTAssertEqual(TodayBackground(stored: background.stored), background)
        }
        XCTAssertEqual(TodayBackground(stored: "zodiac.unicorn"), .waves)
        XCTAssertEqual(TodayBackground(stored: ""), .waves)
        XCTAssertEqual(TodayBackground.all.count, 15)
    }

    func testBackgroundRules() {
        let free = CosmeticUnlocks(bestStreak: 10)
        XCTAssertTrue(free.allows(.waves))
        XCTAssertTrue(free.allows(.zodiac(.ox)))
        XCTAssertFalse(free.allows(.zodiac(.tiger)))
        XCTAssertFalse(free.allows(.goldenDragon), "the Golden Dragon is Premium")
        XCTAssertTrue(CosmeticUnlocks(premium: true).allows(.goldenDragon))
        XCTAssertFalse(CosmeticUnlocks(premium: true).allows(.zodiac(.dragon)), "the earned dragon can't be bought")
    }

    func testBeltIcons() {
        XCTAssertEqual(CosmeticUnlocks(bestGoalDays: 2).beltIcons, [])
        XCTAssertEqual(CosmeticUnlocks(bestGoalDays: 14).beltIcons, [.yellow, .orange, .green])
        XCTAssertEqual(CosmeticUnlocks(bestGoalDays: 0, prestigeLevel: 1).beltIcons.count, 9)
        XCTAssertEqual(CosmeticUnlocks(bestGoalDays: 0, prestigeLevel: 1).beltIcons.suffix(2), [.dan1, .dan6])
    }

    func testEasterEgg() {
        XCTAssertFalse(CosmeticUnlocks(bestStreak: 364).easterEgg)
        XCTAssertTrue(CosmeticUnlocks(bestStreak: 365).easterEgg)
        XCTAssertTrue(CosmeticUnlocks(prestigeLevel: 1).easterEgg)
    }

    func testLookKeepsOnlyWhatIsUnlocked() {
        let free = CosmeticUnlocks(cup: true)
        XCTAssertEqual(free.look(hat: true, plate: true, hand: .orb, suit: true), DropLook())
        XCTAssertEqual(free.look(hat: false, plate: false, hand: .cup, suit: false).hand, .cup)
        let all = CosmeticUnlocks(bestStreak: 400, premium: true, cup: true)
        XCTAssertEqual(all.look(hat: true, plate: true, hand: .stick, suit: true),
                       DropLook(hat: true, plate: true, hand: .stick, suit: true))
    }
}
