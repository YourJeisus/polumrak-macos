import XCTest
@testable import Polumrak

final class ScheduleGateTests: XCTestCase {
    func testEmergencyPauseSurvivesForcedClockEvaluation() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        let deadline = now.addingTimeInterval(3_600)

        XCTAssertEqual(gate.desiredEnabledState(for: true, at: now, force: true), true)
        gate.pause(at: true, until: deadline)

        XCTAssertNil(gate.desiredEnabledState(for: true, at: now.addingTimeInterval(60)))
        XCTAssertNil(gate.desiredEnabledState(
            for: true,
            at: now.addingTimeInterval(120),
            force: true
        ))
        XCTAssertTrue(gate.isPausedUntilBoundary)
    }

    func testPauseClearsOnlyAfterScheduleBoundary() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        let deadline = now.addingTimeInterval(3_600)
        _ = gate.desiredEnabledState(for: true, at: now, force: true)
        gate.pause(at: true, until: deadline)

        XCTAssertEqual(gate.desiredEnabledState(
            for: false,
            at: now.addingTimeInterval(60)
        ), false)
        XCTAssertFalse(gate.isPausedUntilBoundary)
        XCTAssertEqual(gate.desiredEnabledState(
            for: true,
            at: now.addingTimeInterval(120)
        ), true)
    }

    func testExplicitResumeAllowsForcedEvaluation() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        _ = gate.desiredEnabledState(for: true, at: now, force: true)
        gate.pause(at: true, until: now.addingTimeInterval(3_600))
        gate.resume()

        XCTAssertEqual(gate.desiredEnabledState(for: true, at: now, force: true), true)
    }

    func testResetTreatsNextEvaluationAsNewBoundary() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        _ = gate.desiredEnabledState(for: true, at: now, force: true)
        gate.pause(at: true, until: now.addingTimeInterval(3_600))
        gate.reset()

        XCTAssertEqual(gate.desiredEnabledState(for: true, at: now), true)
        XCTAssertFalse(gate.isPausedUntilBoundary)
    }

    func testPauseExpiresAfterSleepingThroughAFullScheduleCycle() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        let deadline = now.addingTimeInterval(3_600)
        _ = gate.desiredEnabledState(for: true, at: now, force: true)
        gate.pause(at: true, until: deadline)

        let nextNight = now.addingTimeInterval(25 * 3_600)
        XCTAssertEqual(gate.desiredEnabledState(
            for: true,
            at: nextNight,
            force: true
        ), true)
        XCTAssertFalse(gate.isPausedUntilBoundary)
        XCTAssertNil(gate.pauseDeadline)
    }

    func testPausedDeadlineCanBeRebasedAfterTimeZoneChange() {
        var gate = ScheduleGate()
        let now = Date(timeIntervalSince1970: 1_000)
        _ = gate.desiredEnabledState(for: true, at: now, force: true)
        gate.pause(at: true, until: now.addingTimeInterval(3_600))

        let rebasedDeadline = now.addingTimeInterval(6 * 3_600)
        gate.updatePauseDeadline(rebasedDeadline)

        XCTAssertNil(gate.desiredEnabledState(
            for: true,
            at: now.addingTimeInterval(2 * 3_600),
            force: true
        ))
        XCTAssertEqual(gate.pauseDeadline, rebasedDeadline)
        XCTAssertEqual(gate.desiredEnabledState(
            for: true,
            at: rebasedDeadline,
            force: true
        ), true)
    }
}
