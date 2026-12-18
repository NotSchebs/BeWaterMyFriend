import XCTest
@testable import SipSensei

/// The monthly report (18 Dec 2026): numbers per finished month, the list, the pop-up.
@MainActor
final class MonthlyReportTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)

    private func water(_ ml: Double, _ d: Date) -> DrinkEntry {
        DrinkEntry(timestamp: d, name: "Water", category: .water, volumeML: ml)
    }

    func testNumbersCountOnlyDaysWithDrinks() {
        var entries = [water(2000, date(2026, 11, 1, 9)), water(2100, date(2026, 11, 2, 9)),
                       water(500, date(2026, 11, 3, 9)),
                       // 4 Nov: nothing logged
                       water(2000, date(2026, 11, 5, 9)), water(2000, date(2026, 11, 6, 9)), water(2000, date(2026, 11, 7, 9)),
                       water(1000, date(2026, 10, 15, 9))]
        let beer = DrinkEntry(timestamp: date(2026, 11, 3, 20), name: "Beer", category: .beer, volumeML: 330, alcoholPercent: 5)
        beer.price = 6
        entries.append(beer)
        let report = MonthlyReports.make(month: date(2026, 11, 20), entries: entries, goals: .constant(2000), boundary: boundary)
        XCTAssertEqual(report.month, date(2026, 11, 1))
        XCTAssertEqual(report.points.count, 30)
        XCTAssertEqual(report.loggedDays, 6)
        XCTAssertEqual(report.goalDays, 5)
        XCTAssertEqual(report.longestGoalRun, 3, "a day without drinks ends a run")
        XCTAssertEqual(report.alcoholFreeDays, 5)
        XCTAssertTrue(report.hasAlcohol)
        XCTAssertEqual(report.spend.total, 6)
        XCTAssertEqual(report.previous?.averageML, 1000, "October, for the ↑/↓")
        XCTAssertNil(report.caffeinePerDay)
    }

    func testStampsCountInTheMonthTheChallengeEnded() {
        let kept = ChallengeResult(kind: .waterEarly, length: 30, startKey: "2026-10-20", kept: 30, judged: 30, daysRun: 30, endedEarly: false)
        let short = ChallengeResult(kind: .steady, length: 7, startKey: "2026-11-02", kept: 7, judged: 7, daysRun: 7, endedEarly: false)
        let report = MonthlyReports.make(month: date(2026, 11, 1), entries: [water(2000, date(2026, 11, 1, 9))],
                                         goals: .constant(2000), boundary: boundary, challenges: [kept, short])
        XCTAssertEqual(report.stamps, [.waterEarly], "ended 18 Nov; 7-day challenges earn no stamp")
    }

    func testFinishedMonthsNewestFirstWithoutTheCurrentOne() {
        let months = MonthlyReports.finishedMonths(firstDay: date(2026, 9, 20), today: date(2026, 12, 18), calendar: zurich)
        XCTAssertEqual(months, [date(2026, 11, 1), date(2026, 10, 1), date(2026, 9, 1)])
        XCTAssertEqual(MonthlyReports.finishedMonths(firstDay: date(2026, 12, 2), today: date(2026, 12, 18), calendar: zurich), [])
        XCTAssertEqual(MonthlyReports.finishedMonths(firstDay: nil, today: date(2026, 12, 18), calendar: zurich), [])
    }

    func testPopUpOncePerMonthAndNotOnTheFirstRun() {
        let first = MonthlyReports.announcement(today: date(2026, 12, 18), lastSeen: nil, lastMonthHadDrinks: true, calendar: zurich)
        XCTAssertNil(first.month, "installing now: the first pop-up is for December")
        XCTAssertEqual(first.seen, "2026-11")
        let january = MonthlyReports.announcement(today: date(2027, 1, 1), lastSeen: first.seen, lastMonthHadDrinks: true, calendar: zurich)
        XCTAssertEqual(january.month, date(2026, 12, 1))
        XCTAssertEqual(january.seen, "2026-12")
        XCTAssertNil(MonthlyReports.announcement(today: date(2027, 1, 9), lastSeen: january.seen, lastMonthHadDrinks: true, calendar: zurich).month,
                     "only once")
        let skipped = MonthlyReports.announcement(today: date(2027, 3, 2), lastSeen: "2026-12", lastMonthHadDrinks: true, calendar: zurich)
        XCTAssertEqual(skipped.month, date(2027, 2, 1), "only the newest after a break")
        XCTAssertNil(MonthlyReports.announcement(today: date(2027, 3, 2), lastSeen: "2027-01", lastMonthHadDrinks: false, calendar: zurich).month,
                     "nothing to announce for a month without drinks")
    }
}
