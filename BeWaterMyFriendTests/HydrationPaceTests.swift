import XCTest
@testable import BeWaterMyFriend

/// The gentle overhydration notes (approved 4 Nov): more than 1 l within an hour,
/// or well past the goal.
final class HydrationPaceTests: XCTestCase {
    private let noon = date(2026, 11, 4, 12, 0)

    private func at(_ minutes: Double, _ ml: Double) -> (time: Date, ml: Double) {
        (noon.addingTimeInterval(minutes * 60), ml)
    }

    private func note(_ drinks: [(time: Date, ml: Double)], nowMinutes: Double, todayML: Double = 1500,
                      goalML: Double = 2000, workout: Bool = false) -> HydrationPace.Note? {
        HydrationPace.note(drinks: drinks, todayML: todayML, goalML: goalML, hadWorkout: workout,
                           now: noon.addingTimeInterval(nowMinutes * 60))
    }

    func testOneLitreIsFineMoreIsNot() {
        XCTAssertNil(note([at(0, 500), at(30, 500)], nowMinutes: 31), "exactly 1 l is fine")
        XCTAssertEqual(note([at(0, 500), at(30, 550)], nowMinutes: 31), .fast(since: at(30, 0).time, afterWorkout: false))
    }

    func testSpreadOverMoreThanAnHourIsFine() {
        XCTAssertNil(note([at(0, 600), at(60, 600)], nowMinutes: 61), "60 min apart: not in the same hour")
        XCTAssertNotNil(note([at(0, 600), at(59, 600)], nowMinutes: 59))
    }

    func testNoteLastsOneHour() {
        let drinks = [at(0, 700), at(10, 400)]
        XCTAssertNotNil(note(drinks, nowMinutes: 69))
        XCTAssertNil(note(drinks, nowMinutes: 70), "gone an hour after it appeared")
    }

    func testAtMostOncePerHour() {
        // Keeps drinking big glasses: the first trigger at 10 min, the next not before 70 min.
        let drinks = [at(0, 700), at(10, 400), at(20, 500), at(40, 500), at(75, 600)]
        XCTAssertEqual(HydrationPace.triggers(drinks: drinks), [at(10, 0).time, at(75, 0).time])
    }

    func testFutureDrinksDontCount() {
        XCTAssertNil(note([at(0, 600), at(30, 600)], nowMinutes: 20))
    }

    func testSaltHintAfterAWorkout() {
        let n = note([at(0, 1100)], nowMinutes: 5, workout: true)
        XCTAssertEqual(n, .fast(since: noon, afterWorkout: true))
        XCTAssertTrue(HydrationPace.text(for: n!).contains("salt"))
        XCTAssertFalse(HydrationPace.text(for: .fast(since: noon, afterWorkout: false)).contains("salt"))
    }

    func testWellPastGoalNeedsBothConditions() {
        XCTAssertEqual(note([], nowMinutes: 0, todayML: 4000, goalML: 2450), .wellPastGoal)
        XCTAssertNil(note([], nowMinutes: 0, todayML: 3600, goalML: 2000), "1.6 l over, but under 4 l")
        XCTAssertNil(note([], nowMinutes: 0, todayML: 4400, goalML: 3000), "over 4 l, but only 1.4 l past the goal")
    }

    func testFastNoteComesFirst() {
        XCTAssertEqual(note([at(0, 1200)], nowMinutes: 1, todayML: 5000), .fast(since: noon, afterWorkout: false))
    }

    func testWordingIsCalm() {
        for line in [CompanionLines.paceNote, CompanionLines.paceNoteAfterWorkout, CompanionLines.wellPastGoalNote] {
            for alarming in ["danger", "warning", "stop", "!"] {
                XCTAssertFalse(line.lowercased().contains(alarming), line)
            }
        }
    }
}
