import XCTest
@testable import Polumrak

final class NightScheduleTests: XCTestCase {
    func testOvernightScheduleIncludesLateEveningAndEarlyMorning() {
        let schedule = NightSchedule(startMinutes: 22 * 60, endMinutes: 7 * 60)

        XCTAssertFalse(schedule.contains(minuteOfDay: 21 * 60 + 59))
        XCTAssertTrue(schedule.contains(minuteOfDay: 22 * 60))
        XCTAssertTrue(schedule.contains(minuteOfDay: 23 * 60 + 59))
        XCTAssertTrue(schedule.contains(minuteOfDay: 0))
        XCTAssertTrue(schedule.contains(minuteOfDay: 6 * 60 + 59))
        XCTAssertFalse(schedule.contains(minuteOfDay: 7 * 60))
    }

    func testSameDayScheduleUsesHalfOpenInterval() {
        let schedule = NightSchedule(startMinutes: 9 * 60, endMinutes: 17 * 60)

        XCTAssertFalse(schedule.contains(minuteOfDay: 8 * 60 + 59))
        XCTAssertTrue(schedule.contains(minuteOfDay: 9 * 60))
        XCTAssertTrue(schedule.contains(minuteOfDay: 16 * 60 + 59))
        XCTAssertFalse(schedule.contains(minuteOfDay: 17 * 60))
    }

    func testEqualTimesMeanAlwaysActive() {
        let schedule = NightSchedule(startMinutes: 0, endMinutes: 0)

        XCTAssertTrue(schedule.contains(minuteOfDay: 0))
        XCTAssertTrue(schedule.contains(minuteOfDay: 12 * 60))
        XCTAssertTrue(schedule.contains(minuteOfDay: 23 * 60 + 59))
    }

    func testMinutesAreNormalizedAcrossDayBoundaries() {
        let schedule = NightSchedule(startMinutes: -120, endMinutes: 25 * 60)

        XCTAssertEqual(schedule.startMinutes, 22 * 60)
        XCTAssertEqual(schedule.endMinutes, 60)
        XCTAssertTrue(schedule.contains(minuteOfDay: -30))
        XCTAssertFalse(schedule.contains(minuteOfDay: 12 * 60))
    }

    func testDateEvaluationUsesProvidedCalendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(
            year: 2026,
            month: 7,
            day: 14,
            hour: 23,
            minute: 30
        ))!
        let schedule = NightSchedule(startMinutes: 22 * 60, endMinutes: 7 * 60)

        XCTAssertTrue(schedule.isActive(at: date, calendar: calendar))
    }

    func testNextBoundaryFindsMorningEndAndEveningStart() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let schedule = NightSchedule(startMinutes: 22 * 60, endMinutes: 7 * 60)
        let lateNight = calendar.date(from: DateComponents(
            year: 2026,
            month: 7,
            day: 14,
            hour: 23,
            minute: 30
        ))!
        let daytime = calendar.date(from: DateComponents(
            year: 2026,
            month: 7,
            day: 15,
            hour: 8
        ))!

        XCTAssertEqual(
            schedule.nextBoundary(after: lateNight, calendar: calendar),
            calendar.date(from: DateComponents(
                year: 2026,
                month: 7,
                day: 15,
                hour: 7
            ))
        )
        XCTAssertEqual(
            schedule.nextBoundary(after: daytime, calendar: calendar),
            calendar.date(from: DateComponents(
                year: 2026,
                month: 7,
                day: 15,
                hour: 22
            ))
        )
    }

    func testAlwaysActiveScheduleHasNoBoundary() {
        let schedule = NightSchedule(startMinutes: 0, endMinutes: 0)

        XCTAssertNil(schedule.nextBoundary(after: Date()))
    }
}
