import AppKit
import CoreGraphics

@MainActor
final class WhitePointController {
    enum Result: Equatable {
        case off
        case applied
        case unavailable
        case restoreFailed
    }

    private struct DisplayState {
        let original: TransferFormula
        let lastApplied: TransferFormula
    }

    private struct PreparedChange {
        let displayID: CGDirectDisplayID
        let previous: TransferFormula
        let original: TransferFormula
        let adjusted: TransferFormula
    }

    private var states: [CGDirectDisplayID: DisplayState] = [:]

    func apply(strength: Double) -> Result {
        let clampedStrength = Self.clampedStrength(strength)

        if clampedStrength <= 0.0001 {
            return restoreAll() ? .off : .restoreFailed
        }

        let displayIDs = activeDisplayIDs()
        guard !displayIDs.isEmpty else { return .unavailable }

        var prepared: [PreparedChange] = []
        prepared.reserveCapacity(displayIDs.count)

        for displayID in displayIDs {
            guard let current = TransferFormula.capture(displayID: displayID) else {
                return .unavailable
            }

            let original: TransferFormula
            if let state = states[displayID],
               current.isApproximatelyEqual(to: state.lastApplied)
                || current.isApproximatelyEqual(to: state.original) {
                original = state.original
            } else {
                // Another display service changed the curve. Treat its latest value as
                // the new baseline instead of overwriting it with our stale snapshot.
                original = current
            }

            prepared.append(PreparedChange(
                displayID: displayID,
                previous: current,
                original: original,
                adjusted: original.adjusted(strength: clampedStrength)
            ))
        }

        var appliedChanges: [PreparedChange] = []
        for change in prepared {
            guard change.adjusted.write(to: change.displayID) == .success else {
                for applied in appliedChanges.reversed() {
                    if applied.previous.write(to: applied.displayID) != .success {
                        // Keep enough state to retry restoration later instead of
                        // forgetting a display left on our adjusted curve.
                        states[applied.displayID] = DisplayState(
                            original: applied.original,
                            lastApplied: applied.adjusted
                        )
                    }
                }
                return .unavailable
            }
            appliedChanges.append(change)
        }

        for change in prepared {
            states[change.displayID] = DisplayState(
                original: change.original,
                lastApplied: change.adjusted
            )
        }

        return .applied
    }

    @discardableResult
    func restoreAll() -> Bool {
        var allRestored = true
        let activeIDs = Set(activeDisplayIDs())

        for displayID in Array(states.keys) {
            guard let state = states[displayID] else { continue }

            if !activeIDs.contains(displayID) {
                // macOS reapplies the display profile when a disconnected display
                // returns. Do not let an unreachable screen force a global reset
                // of every currently active monitor.
                states.removeValue(forKey: displayID)
                continue
            }

            guard let current = TransferFormula.capture(displayID: displayID) else {
                allRestored = false
                continue
            }

            if current.isApproximatelyEqual(to: state.original) {
                states.removeValue(forKey: displayID)
                continue
            }

            if !current.isApproximatelyEqual(to: state.lastApplied) {
                // A newer system or third-party curve owns the display now.
                // Do not overwrite it with an older snapshot.
                states.removeValue(forKey: displayID)
                continue
            }

            if state.original.write(to: displayID) == .success {
                states.removeValue(forKey: displayID)
            } else {
                allRestored = false
            }
        }

        return allRestored && states.isEmpty
    }

    func synchronizeAndApply(strength: Double) -> Result {
        apply(strength: strength)
    }

    func forceRestoreColorSync() {
        CGDisplayRestoreColorSyncSettings()
        states.removeAll()
    }

    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        Array(Set(NSScreen.screens.compactMap(OverlayManager.displayID(for:))))
    }

    private static func clampedStrength(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 0.55)
    }
}

private struct TransferFormula {
    let redMin: CGGammaValue
    let redMax: CGGammaValue
    let redGamma: CGGammaValue
    let greenMin: CGGammaValue
    let greenMax: CGGammaValue
    let greenGamma: CGGammaValue
    let blueMin: CGGammaValue
    let blueMax: CGGammaValue
    let blueGamma: CGGammaValue

    static func capture(displayID: CGDirectDisplayID) -> TransferFormula? {
        var redMin: CGGammaValue = 0
        var redMax: CGGammaValue = 1
        var redGamma: CGGammaValue = 1
        var greenMin: CGGammaValue = 0
        var greenMax: CGGammaValue = 1
        var greenGamma: CGGammaValue = 1
        var blueMin: CGGammaValue = 0
        var blueMax: CGGammaValue = 1
        var blueGamma: CGGammaValue = 1

        let result = CGGetDisplayTransferByFormula(
            displayID,
            &redMin,
            &redMax,
            &redGamma,
            &greenMin,
            &greenMax,
            &greenGamma,
            &blueMin,
            &blueMax,
            &blueGamma
        )

        guard result == .success else { return nil }

        let formula = TransferFormula(
            redMin: redMin,
            redMax: redMax,
            redGamma: redGamma,
            greenMin: greenMin,
            greenMax: greenMax,
            greenGamma: greenGamma,
            blueMin: blueMin,
            blueMax: blueMax,
            blueGamma: blueGamma
        )
        return formula.isValid ? formula : nil
    }

    var isValid: Bool {
        let values = [
            redMin, redMax, redGamma,
            greenMin, greenMax, greenGamma,
            blueMin, blueMax, blueGamma
        ]
        return values.allSatisfy { $0.isFinite }
            && redMin < redMax
            && greenMin < greenMax
            && blueMin < blueMax
            && redGamma > 0
            && greenGamma > 0
            && blueGamma > 0
    }

    func adjusted(strength: Double) -> TransferFormula {
        let transmission = CGGammaValue(1.0 - strength)
        return TransferFormula(
            redMin: redMin,
            redMax: scaledMaximum(redMin, redMax, transmission),
            redGamma: redGamma,
            greenMin: greenMin,
            greenMax: scaledMaximum(greenMin, greenMax, transmission),
            greenGamma: greenGamma,
            blueMin: blueMin,
            blueMax: scaledMaximum(blueMin, blueMax, transmission),
            blueGamma: blueGamma
        )
    }

    func write(to displayID: CGDirectDisplayID) -> CGError {
        CGSetDisplayTransferByFormula(
            displayID,
            redMin,
            redMax,
            redGamma,
            greenMin,
            greenMax,
            greenGamma,
            blueMin,
            blueMax,
            blueGamma
        )
    }

    func isApproximatelyEqual(
        to other: TransferFormula,
        tolerance: CGGammaValue = 0.002
    ) -> Bool {
        let pairs: [(CGGammaValue, CGGammaValue)] = [
            (redMin, other.redMin),
            (redMax, other.redMax),
            (redGamma, other.redGamma),
            (greenMin, other.greenMin),
            (greenMax, other.greenMax),
            (greenGamma, other.greenGamma),
            (blueMin, other.blueMin),
            (blueMax, other.blueMax),
            (blueGamma, other.blueGamma)
        ]
        return pairs.allSatisfy { abs($0.0 - $0.1) <= tolerance }
    }

    private func scaledMaximum(
        _ minimum: CGGammaValue,
        _ maximum: CGGammaValue,
        _ transmission: CGGammaValue
    ) -> CGGammaValue {
        minimum + (maximum - minimum) * transmission
    }
}
