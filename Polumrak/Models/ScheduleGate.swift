import Foundation

/// Keeps a manual safety pause in force until the schedule crosses a boundary.
struct ScheduleGate {
    private(set) var lastScheduledState: Bool?
    private(set) var isPausedUntilBoundary = false
    private(set) var pauseDeadline: Date?

    mutating func reset() {
        lastScheduledState = nil
        isPausedUntilBoundary = false
        pauseDeadline = nil
    }

    mutating func pause(at scheduledState: Bool, until deadline: Date?) {
        lastScheduledState = scheduledState
        isPausedUntilBoundary = scheduledState
        pauseDeadline = scheduledState ? deadline : nil
    }

    mutating func resume() {
        isPausedUntilBoundary = false
        pauseDeadline = nil
    }

    mutating func updatePauseDeadline(_ deadline: Date?) {
        guard isPausedUntilBoundary else { return }
        pauseDeadline = deadline
    }

    mutating func desiredEnabledState(
        for scheduledState: Bool,
        at date: Date,
        force: Bool = false
    ) -> Bool? {
        if let pauseDeadline, date >= pauseDeadline {
            reset()
        }

        let crossedBoundary = lastScheduledState == nil || lastScheduledState != scheduledState
        lastScheduledState = scheduledState

        if crossedBoundary {
            isPausedUntilBoundary = false
            pauseDeadline = nil
            return scheduledState
        }

        if isPausedUntilBoundary {
            return nil
        }

        return force ? scheduledState : nil
    }
}
