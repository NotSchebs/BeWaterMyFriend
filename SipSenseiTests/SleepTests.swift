import XCTest
@testable import SipSensei

/// Sleep from Health (11 Nov 2026): nights, the usual bedtime, and the
/// Sleep & drinking comparison. A pattern, not proof.
@MainActor
final class SleepTests: XCTestCase {
    private let boundary = DayBoundary(dayEndMinutes: 0, calendar: zurich)

    func testSamplesMergeIntoNightsAndNapsAreLeftOut() {
        let samples = [
            DateInterval(start: date(2026, 11, 10, 23, 10), end: date(2026, 11, 11, 1, 0)),
            DateInterval(start: date(2026, 11, 11, 1, 5), end: date(2026, 11, 11, 6, 30)),  // woke for 5 minutes
            DateInterval(start: date(2026, 11, 11, 14, 0), end: date(2026, 11, 11, 14, 40)),  // a nap
        ]
        let nights = Sleep.nights(from: samples)
        XCTAssertEqual(nights.count, 1)
        XCTAssertEqual(nights[0].start, date(2026, 11, 10, 23, 10))
        XCTAssertEqual(nights[0].end, date(2026, 11, 11, 6, 30))
        XCTAssertEqual(nights[0].asleepHours, 7.25, accuracy: 0.001, "the 5 minutes awake don't count")
    }

    /// Watch and iPhone can both record the same night: overlaps count once.
    func testOverlappingSourcesAreNotCountedTwice() {
        let nights = Sleep.nights(from: [
            DateInterval(start: date(2026, 11, 10, 23), end: date(2026, 11, 11, 7)),
            DateInterval(start: date(2026, 11, 10, 23, 30), end: date(2026, 11, 11, 6)),
            DateInterval(start: date(2026, 11, 11, 6, 30), end: date(2026, 11, 11, 7, 30)),
        ])
        XCTAssertEqual(nights.count, 1)
        XCTAssertEqual(nights[0].asleepHours, 8.5, accuracy: 0.001)
    }

    func testANightBelongsToTheDayBeforeIt() {
        let night = Sleep.Night(start: date(2026, 11, 11, 0, 30), end: date(2026, 11, 11, 7), asleepHours: 6.5)
        XCTAssertEqual(Sleep.day(before: night, calendar: zurich), date(2026, 11, 10), "after midnight still follows 10 Nov")
    }

    func testANightAcrossTheClockChangeCountsRealTime() {
        // 25 Oct 2026, Zurich: the clock goes back an hour at 03:00.
        let nights = Sleep.nights(from: [DateInterval(start: date(2026, 10, 24, 23), end: date(2026, 10, 25, 7))])
        XCTAssertEqual(nights[0].asleepHours, 9, accuracy: 0.001)
    }

    func testUsualBedtimeWrapsAroundMidnight() {
        let nights = [(23, 0), (23, 30), (0, 30)].map { h, m in
            Sleep.Night(start: date(2026, 11, h == 0 ? 11 : 10, h, m), end: date(2026, 11, 11, 7), asleepHours: 7)
        }
        XCTAssertEqual(Sleep.usualBedtimeMinutes(nights, calendar: zurich), 23 * 60 + 30, "median 23:30, not noon")
        XCTAssertNil(Sleep.usualBedtimeMinutes([], calendar: zurich))
    }

    func testCompareNightsAfterLateCaffeine() throws {
        var entries: [DrinkEntry] = []
        var nights: [Sleep.Night] = []
        for day in 1...8 {
            let late = day <= 4
            var n = Nutrients()
            n.caffeineMg = 100
            entries.append(DrinkEntry(timestamp: date(2026, 11, day, late ? 17 : 9), name: "Coffee", category: .coffee,
                                      volumeML: 100, nutrientsPer100ml: n))
            nights.append(Sleep.Night(start: date(2026, 11, day, 23), end: date(2026, 11, day + 1, 7),
                                      asleepHours: late ? 6.5 : 7.5))
        }
        let groups = Sleep.compare(nights: nights, entries: entries, goals: .constant(2000), rules: HabitRules(), boundary: boundary)
        let caffeine = try XCTUnwrap(groups.first { $0.group == .lateCaffeine })
        XCTAssertEqual(try XCTUnwrap(caffeine.thoseNights), 6.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(caffeine.otherNights), 7.5, accuracy: 0.001)
        XCTAssertEqual(caffeine.count, 4)
        let alcohol = try XCTUnwrap(groups.first { $0.group == .alcohol })
        XCTAssertNil(alcohol.thoseNights, "no nights after alcohol: not enough to say anything")
    }

    func testFewerThanThreeNightsIsNotEnough() {
        let entries = [DrinkEntry(timestamp: date(2026, 11, 1, 20), name: "Beer", category: .beer, volumeML: 500, alcoholPercent: 5)]
        let nights = [Sleep.Night(start: date(2026, 11, 1, 23), end: date(2026, 11, 2, 7), asleepHours: 7)]
        let groups = Sleep.compare(nights: nights, entries: entries, goals: .constant(2000), rules: HabitRules(), boundary: boundary)
        XCTAssertTrue(groups.allSatisfy { $0.thoseNights == nil || $0.otherNights == nil })
    }

    func testNightsAfterDaysWithoutDrinksAreLeftOut() {
        let nights = (1...5).map { Sleep.Night(start: date(2026, 11, $0, 23), end: date(2026, 11, $0 + 1, 7), asleepHours: 7) }
        let groups = Sleep.compare(nights: nights, entries: [], goals: .constant(2000), rules: HabitRules(), boundary: boundary)
        XCTAssertTrue(groups.allSatisfy { $0.count == 0 && $0.otherNights == nil }, "no data is not 'other nights'")
    }

    /// A bedtime after midnight belongs to the coming night, not this morning.
    func testBedtimeAfterMidnightIsTonight() {
        let today = date(2026, 11, 10)
        XCTAssertEqual(Sleep.bedtime(23 * 60, on: today, boundary: boundary), date(2026, 11, 10, 23))
        XCTAssertEqual(Sleep.bedtime(30, on: today, boundary: boundary), date(2026, 11, 11, 0, 30))
        let late = DayBoundary(dayEndMinutes: 180, calendar: zurich)
        XCTAssertEqual(Sleep.bedtime(30, on: today, boundary: late), date(2026, 11, 11, 0, 30))
        XCTAssertEqual(Sleep.bedtime(22 * 60, on: today, boundary: late), date(2026, 11, 10, 22))
    }
}
