import AppKit
import CoreGraphics

@MainActor
final class WhitePointController {
    static let recoveryRecordsKey = "displayTransfer.recoveryRecords.v1"
    static let recoveryDirtyKey = "displayTransfer.recoveryDirty.v1"
    private static let legacyRecoveryMarkerKey = "displayTransfer.needsRecovery"

    enum Result: Equatable {
        case off
        case applied
        case unavailable
        case restoreFailed
    }

    private struct DisplayState {
        let original: TransferFormula
        let lastApplied: TransferFormula
        let previousApplied: TransferFormula?

        func owns(_ formula: TransferFormula) -> Bool {
            formula.isApproximatelyEqual(to: lastApplied)
                || previousApplied?.isApproximatelyEqual(to: formula) == true
        }
    }

    private struct PreparedChange {
        let displayID: CGDirectDisplayID
        let previous: TransferFormula
        let original: TransferFormula
        let adjusted: TransferFormula
    }

    private struct RecoveryRecord: Codable {
        let displayID: CGDirectDisplayID
        let original: TransferFormula
        let lastApplied: TransferFormula
        let previousApplied: TransferFormula?
    }

    private var states: [CGDirectDisplayID: DisplayState] = [:]
    private let defaults: UserDefaults
    private let restoreColorSync: () -> Void
    private let activeDisplayIDsProvider: @MainActor () -> [CGDirectDisplayID]
    private let captureFormula: (CGDirectDisplayID) -> TransferFormula?
    private let writeFormula: (TransferFormula, CGDirectDisplayID) -> CGError
    private let beforeApplyingChanges: () -> Void

    init(
        defaults: UserDefaults = .standard,
        recoverIfNeeded: Bool = false,
        activeDisplayIDs: @escaping @MainActor () -> [CGDirectDisplayID] = {
            WhitePointController.onlineDisplayIDs()
        },
        captureFormula: @escaping (CGDirectDisplayID) -> TransferFormula? = {
            TransferFormula.capture(displayID: $0)
        },
        writeFormula: @escaping (TransferFormula, CGDirectDisplayID) -> CGError = {
            $0.write(to: $1)
        },
        beforeApplyingChanges: @escaping () -> Void = {},
        restoreColorSync: @escaping () -> Void = {
            CGDisplayRestoreColorSyncSettings()
        }
    ) {
        self.defaults = defaults
        self.activeDisplayIDsProvider = activeDisplayIDs
        self.captureFormula = captureFormula
        self.writeFormula = writeFormula
        self.beforeApplyingChanges = beforeApplyingChanges
        self.restoreColorSync = restoreColorSync

        if recoverIfNeeded {
            recoverInterruptedChanges()
        }
    }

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
            guard let current = captureFormula(displayID) else {
                return .unavailable
            }

            let original: TransferFormula
            if let state = states[displayID],
               state.owns(current)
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

        persistPlannedRecovery(prepared)
        beforeApplyingChanges()
        for change in prepared {
            let writeResult = writeFormula(change.adjusted, change.displayID)
            let verified = captureFormula(change.displayID)
            guard writeResult == .success,
                  verified?.isApproximatelyEqual(to: change.adjusted) == true else {
                for applied in prepared where applied.displayID != change.displayID {
                    guard let current = captureFormula(applied.displayID),
                          current.isApproximatelyEqual(to: applied.adjusted) else {
                        continue
                    }
                    states[applied.displayID] = DisplayState(
                        original: applied.original,
                        lastApplied: applied.adjusted,
                        previousApplied: applied.previous
                    )
                }

                if let verified,
                   verified.isApproximatelyEqual(to: change.adjusted) {
                    states[change.displayID] = DisplayState(
                        original: change.original,
                        lastApplied: change.adjusted,
                        previousApplied: change.previous
                    )
                } else if verified == nil {
                    states[change.displayID] = DisplayState(
                        original: change.original,
                        lastApplied: change.adjusted,
                        previousApplied: change.previous
                    )
                } else if verified?.isApproximatelyEqual(
                    to: change.previous
                ) == false {
                    // An unexpected third value may belong to ColorSync or
                    // another utility. Never claim or overwrite it.
                    states.removeValue(forKey: change.displayID)
                }
                persistCurrentRecovery()
                return .unavailable
            }
        }

        for change in prepared {
            states[change.displayID] = DisplayState(
                original: change.original,
                lastApplied: change.adjusted,
                previousApplied: nil
            )
        }
        persistCurrentRecovery(synchronize: false)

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

            guard let current = captureFormula(displayID) else {
                allRestored = false
                continue
            }

            if current.isApproximatelyEqual(to: state.original) {
                states.removeValue(forKey: displayID)
                continue
            }

            if !state.owns(current) {
                // A newer system or third-party curve owns the display now.
                // Do not overwrite it with an older snapshot.
                states.removeValue(forKey: displayID)
                continue
            }

            let writeResult = writeFormula(state.original, displayID)
            let verified = writeResult == .success
                ? captureFormula(displayID)
                : nil
            if writeResult == .success,
               verified?.isApproximatelyEqual(to: state.original) == true {
                states.removeValue(forKey: displayID)
            } else {
                allRestored = false
            }
        }

        let restored = allRestored && states.isEmpty
        persistCurrentRecovery()
        return restored
    }

    @discardableResult
    func forceRestoreColorSync() -> Bool {
        restoreColorSync()

        let activeIDs = Set(activeDisplayIDs())
        for displayID in Array(states.keys) {
            guard let state = states[displayID] else { continue }
            guard activeIDs.contains(displayID) else {
                states.removeValue(forKey: displayID)
                continue
            }
            guard let current = captureFormula(displayID) else {
                continue
            }
            if current.isApproximatelyEqual(to: state.original)
                || !state.owns(current) {
                states.removeValue(forKey: displayID)
            }
        }
        persistCurrentRecovery()
        return states.isEmpty
    }

    var hasPendingRecovery: Bool {
        let records = loadRecoveryRecords()
        return !records.isEmpty
            || defaults.bool(forKey: Self.recoveryDirtyKey)
            || defaults.bool(forKey: Self.legacyRecoveryMarkerKey)
    }

    func recoverInterruptedChanges() {
        let records = loadRecoveryRecords()
        guard !records.isEmpty else {
            if defaults.bool(forKey: Self.recoveryDirtyKey)
                || defaults.bool(forKey: Self.legacyRecoveryMarkerKey) {
                // A corrupt journal and the short-lived pre-record format cannot
                // prove per-display ownership. Migrate only after one guarded
                // ColorSync reset, with the fallback overlay already visible.
                restoreColorSync()
                persistRecoveryRecords([])
            }
            clearLegacyRecoveryMarker()
            return
        }

        let activeIDs = Set(activeDisplayIDs())
        var pending: [RecoveryRecord] = []

        for record in records {
            guard activeIDs.contains(record.displayID) else {
                // The system reapplies the profile when a disconnected display
                // returns, matching the live restoration policy below.
                continue
            }
            guard let current = captureFormula(record.displayID) else {
                states[record.displayID] = DisplayState(
                    original: record.original,
                    lastApplied: record.lastApplied,
                    previousApplied: record.previousApplied
                )
                pending.append(record)
                continue
            }
            let recordOwnsCurrent = current.isApproximatelyEqual(
                to: record.lastApplied
            ) || record.previousApplied?.isApproximatelyEqual(to: current) == true
            guard recordOwnsCurrent else {
                // Another service owns the display now. Never replace its newer
                // curve with our stale pre-crash snapshot.
                continue
            }

            let writeResult = writeFormula(record.original, record.displayID)
            let verified = writeResult == .success
                ? captureFormula(record.displayID)
                : nil
            if writeResult != .success
                || verified?.isApproximatelyEqual(to: record.original) != true {
                states[record.displayID] = DisplayState(
                    original: record.original,
                    lastApplied: record.lastApplied,
                    previousApplied: record.previousApplied
                )
                pending.append(record)
            }
        }

        persistRecoveryRecords(pending)
        clearLegacyRecoveryMarker()
    }

    private func persistPlannedRecovery(_ prepared: [PreparedChange]) {
        var recordsByID = Dictionary(
            uniqueKeysWithValues: states.map { displayID, state in
                (displayID, RecoveryRecord(
                    displayID: displayID,
                    original: state.original,
                    lastApplied: state.lastApplied,
                    previousApplied: state.previousApplied
                ))
            }
        )
        for change in prepared {
            recordsByID[change.displayID] = RecoveryRecord(
                displayID: change.displayID,
                original: change.original,
                lastApplied: change.adjusted,
                previousApplied: change.previous
            )
        }
        persistRecoveryRecords(Array(recordsByID.values))
    }

    private func persistCurrentRecovery(synchronize: Bool = true) {
        let records = states.map { displayID, state in
            RecoveryRecord(
                displayID: displayID,
                original: state.original,
                lastApplied: state.lastApplied,
                previousApplied: state.previousApplied
            )
        }
        persistRecoveryRecords(records, synchronize: synchronize)
    }

    private func loadRecoveryRecords() -> [RecoveryRecord] {
        guard let data = defaults.data(forKey: Self.recoveryRecordsKey) else {
            return []
        }
        guard let records = try? JSONDecoder().decode(
            [RecoveryRecord].self,
            from: data
        ) else {
            markRecoveryJournalDirty()
            return []
        }
        let validRecords = records.filter {
            $0.displayID != 0
                && $0.original.isValid
                && $0.lastApplied.isValid
                && ($0.previousApplied?.isValid ?? true)
        }
        if validRecords.count != records.count {
            markRecoveryJournalDirty()
            return []
        }
        return validRecords
    }

    private func persistRecoveryRecords(
        _ records: [RecoveryRecord],
        synchronize: Bool = true
    ) {
        if records.isEmpty {
            defaults.removeObject(forKey: Self.recoveryRecordsKey)
            defaults.removeObject(forKey: Self.recoveryDirtyKey)
        } else {
            defaults.set(true, forKey: Self.recoveryDirtyKey)
            if let data = try? JSONEncoder().encode(records) {
                defaults.set(data, forKey: Self.recoveryRecordsKey)
            }
        }
        if synchronize {
            // A stale record is safe; a missing record after a crash is not.
            defaults.synchronize()
        }
    }

    private func markRecoveryJournalDirty() {
        guard !defaults.bool(forKey: Self.recoveryDirtyKey) else { return }
        defaults.set(true, forKey: Self.recoveryDirtyKey)
        defaults.synchronize()
    }

    private func clearLegacyRecoveryMarker() {
        guard defaults.object(forKey: Self.legacyRecoveryMarkerKey) != nil else {
            return
        }
        defaults.removeObject(forKey: Self.legacyRecoveryMarkerKey)
        defaults.synchronize()
    }

    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        Array(Set(activeDisplayIDsProvider()))
    }

    private static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success,
              displayCount > 0 else {
            return []
        }

        var displayIDs = Array(
            repeating: CGDirectDisplayID(0),
            count: Int(displayCount)
        )
        guard CGGetOnlineDisplayList(
            displayCount,
            &displayIDs,
            &displayCount
        ) == .success else {
            return []
        }
        return Array(displayIDs.prefix(Int(displayCount)))
    }

    private static func clampedStrength(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 0.55)
    }
}

struct TransferFormula: Codable {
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
            && redMin >= 0 && greenMin >= 0 && blueMin >= 0
            && redMax <= 1 && greenMax <= 1 && blueMax <= 1
            && redMin < redMax
            && greenMin < greenMax
            && blueMin < blueMax
            && redGamma > 0
            && greenGamma > 0
            && blueGamma > 0
            && redGamma <= 10
            && greenGamma <= 10
            && blueGamma <= 10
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
