import CoreGraphics
import XCTest
@testable import Polumrak

final class DimmingPlanTests: XCTestCase {
    func testDisabledPlanRestoresBothEffects() {
        let plan = DimmingPlan.make(
            isEnabled: false,
            dimmingLevel: 1.0,
            whitePointStrength: 0.55,
            seamlessModeEnabled: true
        )

        XCTAssertEqual(plan, .disabled)
        XCTAssertEqual(plan.totalTransmission, 1.0, accuracy: 0.000_001)
    }

    func testCompatibilityModePreservesExistingSplit() {
        let plan = DimmingPlan.make(
            isEnabled: true,
            dimmingLevel: 0.2,
            whitePointStrength: 0.25,
            seamlessModeEnabled: false
        )

        XCTAssertEqual(plan.displayStrength, 0.25, accuracy: 0.000_001)
        XCTAssertEqual(plan.overlayAlpha, 0.5, accuracy: 0.000_001)
        XCTAssertEqual(plan.totalTransmission, 0.375, accuracy: 0.000_001)
    }

    func testSeamlessModeKeepsSafetyOverlayForModerateDimming() {
        let plan = DimmingPlan.make(
            isEnabled: true,
            dimmingLevel: 0.2,
            whitePointStrength: 0.0,
            seamlessModeEnabled: true
        )

        let expectedShare = 1.0 - sqrt(0.5)
        XCTAssertEqual(plan.displayStrength, expectedShare, accuracy: 0.000_001)
        XCTAssertEqual(plan.overlayAlpha, expectedShare, accuracy: 0.000_001)
        XCTAssertGreaterThan(plan.overlayAlpha, 0.0)
        XCTAssertEqual(plan.totalTransmission, 0.5, accuracy: 0.000_001)
    }

    func testSeamlessModeCapsDisplayAndUsesOverlayForDeepDimming() {
        let plan = DimmingPlan.make(
            isEnabled: true,
            dimmingLevel: 1.0,
            whitePointStrength: 0.0,
            seamlessModeEnabled: true
        )

        XCTAssertEqual(
            plan.displayStrength,
            DimmingPlan.maximumDisplayStrength,
            accuracy: 0.000_001
        )
        XCTAssertGreaterThan(plan.overlayAlpha, 0.0)
        XCTAssertEqual(
            plan.totalTransmission,
            DimmingCurve.transmission(for: 1.0),
            accuracy: 0.000_001
        )
        XCTAssertGreaterThan(plan.totalTransmission, 0.0)
    }

    func testWhitePointAndSeamlessEffectsDoNotAccumulate() {
        let plan = DimmingPlan.make(
            isEnabled: true,
            dimmingLevel: 0.2,
            whitePointStrength: 0.25,
            seamlessModeEnabled: true
        )
        let expected = DimmingCurve.transmission(for: 0.2) * 0.75

        XCTAssertEqual(plan.totalTransmission, expected, accuracy: 0.000_001)
    }

    func testSeamlessModeNeverRemovesSafetyOverlayWhileDimming() {
        for step in 1...100 {
            let plan = DimmingPlan.make(
                isEnabled: true,
                dimmingLevel: Double(step) / 100.0,
                whitePointStrength: 0.0,
                seamlessModeEnabled: true
            )

            XCTAssertGreaterThan(plan.overlayAlpha, 0.0)
            XCTAssertLessThanOrEqual(
                plan.displayStrength,
                DimmingPlan.maximumDisplayStrength
            )
        }
    }

    func testTransitionIntoSeamlessModeAppliesDisplayFirst() {
        let compatible = DimmingPlan(
            displayStrength: 0.0,
            overlayAlpha: 0.5
        )
        let seamless = DimmingPlan(
            displayStrength: 0.5,
            overlayAlpha: 0.0
        )

        XCTAssertEqual(
            DimmingTransition.applicationOrder(from: compatible, to: seamless),
            .displayFirst
        )
    }

    func testTransitionOutOfSeamlessModeAppliesOverlayFirst() {
        let seamless = DimmingPlan(
            displayStrength: 0.5,
            overlayAlpha: 0.0
        )
        let compatible = DimmingPlan(
            displayStrength: 0.0,
            overlayAlpha: 0.5
        )

        XCTAssertEqual(
            DimmingTransition.applicationOrder(from: seamless, to: compatible),
            .overlayFirst
        )
    }
}

@MainActor
final class DisplayTransferRecoveryTests: XCTestCase {
    func testInterruptedCurveRestoresOnlyOwnedDisplay() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        var globalRestoreCount = 0
        var controller: WhitePointController? = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false,
            restoreColorSync: { globalRestoreCount += 1 }
        )

        XCTAssertEqual(controller?.apply(strength: 0.4), .applied)
        XCTAssertFalse(display.current.isApproximatelyEqual(to: .identity))
        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        controller = nil

        let recoveredController = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: true,
            restoreColorSync: { globalRestoreCount += 1 }
        )

        XCTAssertTrue(display.current.isApproximatelyEqual(to: .identity))
        XCTAssertNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        XCTAssertEqual(globalRestoreCount, 0)
        withExtendedLifetime(recoveredController) {}
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testRecoveryDoesNotOverwriteNewerThirdPartyCurve() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        var controller: WhitePointController? = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )
        XCTAssertEqual(controller?.apply(strength: 0.4), .applied)
        controller = nil

        let thirdPartyCurve = TransferFormula.identity.adjusted(strength: 0.15)
        display.current = thirdPartyCurve
        let recoveredController = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: true
        )

        XCTAssertTrue(display.current.isApproximatelyEqual(to: thirdPartyCurve))
        XCTAssertNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        withExtendedLifetime(recoveredController) {}
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testInertControllerDoesNotTouchPendingRecovery() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        let primary = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )
        XCTAssertEqual(primary.apply(strength: 0.4), .applied)
        let appliedCurve = display.current

        let inert = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )

        XCTAssertTrue(display.current.isApproximatelyEqual(to: appliedCurve))
        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        withExtendedLifetime(inert) {}
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testFailedRecoveryRemainsArmedForNextRestoreAttempt() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        var first: WhitePointController? = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )
        XCTAssertEqual(first?.apply(strength: 0.4), .applied)
        first = nil
        display.writeSucceeds = false

        let recovering = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: true
        )

        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        XCTAssertEqual(recovering.apply(strength: 0.0), .restoreFailed)
        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testAcceptedButUnreadableWriteFallsBackAsUnavailable() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        display.appliesWrites = false
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )

        XCTAssertEqual(controller.apply(strength: 0.4), .unavailable)
        XCTAssertTrue(display.current.isApproximatelyEqual(to: .identity))
        XCTAssertNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testAcceptedButIneffectiveRestoreKeepsRecoveryRecord() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )
        XCTAssertEqual(controller.apply(strength: 0.4), .applied)
        display.appliesWrites = false

        XCTAssertFalse(controller.restoreAll())
        XCTAssertFalse(display.current.isApproximatelyEqual(to: .identity))
        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testPlannedRecoveryOwnsPreviousCurveBeforeSecondWrite() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        var simulateCrashWindow = false
        var recoveredPreviousCurve = false
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false,
            beforeApplyingChanges: {
                guard simulateCrashWindow else { return }
                simulateCrashWindow = false
                let recovery = self.makeController(
                    defaults: defaults,
                    display: display,
                    recoverIfNeeded: true
                )
                recoveredPreviousCurve = display.current.isApproximatelyEqual(
                    to: .identity
                )
                withExtendedLifetime(recovery) {}
            }
        )
        XCTAssertEqual(controller.apply(strength: 0.2), .applied)

        simulateCrashWindow = true
        XCTAssertEqual(controller.apply(strength: 0.4), .applied)

        XCTAssertTrue(recoveredPreviousCurve)
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testLegacyMarkerTriggersOneGuardedGlobalRecovery() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(true, forKey: "displayTransfer.needsRecovery")
        let display = FakeTransferDisplay()
        var globalRestoreCount = 0
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false,
            restoreColorSync: { globalRestoreCount += 1 }
        )

        XCTAssertTrue(controller.hasPendingRecovery)
        controller.recoverInterruptedChanges()

        XCTAssertEqual(globalRestoreCount, 1)
        XCTAssertFalse(defaults.bool(forKey: "displayTransfer.needsRecovery"))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testUnverifiedGlobalRestoreDoesNotForgetOwnedCurve() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let display = FakeTransferDisplay()
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false
        )
        XCTAssertEqual(controller.apply(strength: 0.4), .applied)

        XCTAssertFalse(controller.forceRestoreColorSync())

        XCTAssertNotNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        XCTAssertFalse(display.current.isApproximatelyEqual(to: .identity))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testCorruptRecoveryJournalTriggersGuardedGlobalReset() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.set(Data([0xFF, 0x00]), forKey: WhitePointController.recoveryRecordsKey)
        let display = FakeTransferDisplay()
        var globalRestoreCount = 0
        let controller = makeController(
            defaults: defaults,
            display: display,
            recoverIfNeeded: false,
            restoreColorSync: { globalRestoreCount += 1 }
        )

        XCTAssertTrue(controller.hasPendingRecovery)
        controller.recoverInterruptedChanges()

        XCTAssertEqual(globalRestoreCount, 1)
        XCTAssertNil(defaults.data(forKey: WhitePointController.recoveryRecordsKey))
        XCTAssertFalse(defaults.bool(forKey: WhitePointController.recoveryDirtyKey))
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testPartialMultiDisplayFailureIsRestoredOnlyAfterCallerRequestsIt() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let ids: [CGDirectDisplayID] = [41, 42]
        var curves = Dictionary(
            uniqueKeysWithValues: ids.map { ($0, TransferFormula.identity) }
        )
        var writeCount = 0
        let controller = WhitePointController(
            defaults: defaults,
            recoverIfNeeded: false,
            activeDisplayIDs: { ids },
            captureFormula: { curves[$0] },
            writeFormula: { formula, displayID in
                writeCount += 1
                curves[displayID] = formula
                return writeCount == 2 ? .failure : .success
            }
        )

        XCTAssertEqual(controller.apply(strength: 0.4), .unavailable)
        XCTAssertEqual(
            curves.values.filter { !$0.isApproximatelyEqual(to: .identity) }.count,
            2
        )

        XCTAssertTrue(controller.restoreAll())
        XCTAssertTrue(curves.values.allSatisfy {
            $0.isApproximatelyEqual(to: .identity)
        })
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testMultiDisplayFailureDoesNotOverwriteNewerExternalCurve() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let ids: [CGDirectDisplayID] = [51, 52]
        var curves = Dictionary(
            uniqueKeysWithValues: ids.map { ($0, TransferFormula.identity) }
        )
        let externalCurve = TransferFormula.identity.adjusted(strength: 0.12)
        var firstWrittenID: CGDirectDisplayID?
        let controller = WhitePointController(
            defaults: defaults,
            recoverIfNeeded: false,
            activeDisplayIDs: { ids },
            captureFormula: { curves[$0] },
            writeFormula: { formula, displayID in
                if let firstWrittenID {
                    curves[firstWrittenID] = externalCurve
                    return .failure
                }
                firstWrittenID = displayID
                curves[displayID] = formula
                return .success
            }
        )

        XCTAssertEqual(controller.apply(strength: 0.4), .unavailable)
        XCTAssertTrue(controller.restoreAll())
        XCTAssertTrue(
            curves[firstWrittenID!]?.isApproximatelyEqual(to: externalCurve) == true
        )
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testFailedDisplayDoesNotClaimUnexpectedExternalCurve() {
        let suiteName = "app.polumrak.recovery-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let ids: [CGDirectDisplayID] = [61, 62]
        var curves = Dictionary(
            uniqueKeysWithValues: ids.map { ($0, TransferFormula.identity) }
        )
        let externalCurve = TransferFormula.identity.adjusted(strength: 0.11)
        var writeCount = 0
        var failedDisplayID: CGDirectDisplayID?
        let controller = WhitePointController(
            defaults: defaults,
            recoverIfNeeded: false,
            activeDisplayIDs: { ids },
            captureFormula: { curves[$0] },
            writeFormula: { formula, displayID in
                writeCount += 1
                if writeCount == 2 {
                    failedDisplayID = displayID
                    curves[displayID] = externalCurve
                    return .failure
                }
                curves[displayID] = formula
                return .success
            }
        )

        XCTAssertEqual(controller.apply(strength: 0.4), .unavailable)
        XCTAssertTrue(controller.restoreAll())
        XCTAssertTrue(
            curves[failedDisplayID!]?.isApproximatelyEqual(to: externalCurve) == true
        )
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDisplayFailureCoversScreenBeforeRestoringCurve() {
        var operations: [String] = []
        let target = DimmingPlan(
            displayStrength: 0.5,
            overlayAlpha: 0.0
        )

        let recovered = DimmingFailureRecovery.recover(
            target: target,
            setOverlayAlpha: { alpha in
                operations.append("overlay:\(alpha)")
            },
            restoreDisplay: {
                operations.append("restore")
                return true
            },
            forceRestoreDisplay: {
                operations.append("force")
                return false
            }
        )

        XCTAssertEqual(
            operations,
            ["overlay:0.5", "restore"]
        )
        XCTAssertTrue(recovered.displayRestored)
        XCTAssertEqual(recovered.plan.displayStrength, 0.0, accuracy: 0.000_001)
        XCTAssertEqual(recovered.plan.overlayAlpha, 0.5, accuracy: 0.000_001)
    }

    func testDisplayFailureForcesRestoreOnlyAfterFallbackOverlay() {
        var operations: [String] = []
        let target = DimmingPlan(
            displayStrength: 0.5,
            overlayAlpha: 0.0
        )

        let recovered = DimmingFailureRecovery.recover(
            target: target,
            setOverlayAlpha: { _ in operations.append("overlay") },
            restoreDisplay: {
                operations.append("restore")
                return false
            },
            forceRestoreDisplay: {
                operations.append("force")
                return false
            }
        )

        XCTAssertEqual(operations, ["overlay", "restore", "force"])
        XCTAssertFalse(recovered.displayRestored)
    }

    private func makeController(
        defaults: UserDefaults,
        display: FakeTransferDisplay,
        recoverIfNeeded: Bool,
        beforeApplyingChanges: @escaping () -> Void = {},
        restoreColorSync: @escaping () -> Void = {}
    ) -> WhitePointController {
        WhitePointController(
            defaults: defaults,
            recoverIfNeeded: recoverIfNeeded,
            activeDisplayIDs: { [display.id] },
            captureFormula: { displayID in
                displayID == display.id ? display.current : nil
            },
            writeFormula: { formula, displayID in
                display.write(formula, to: displayID)
            },
            beforeApplyingChanges: beforeApplyingChanges,
            restoreColorSync: restoreColorSync
        )
    }
}

private final class FakeTransferDisplay {
    let id: CGDirectDisplayID = 42
    var current = TransferFormula.identity
    var writeSucceeds = true
    var appliesWrites = true

    func write(
        _ formula: TransferFormula,
        to displayID: CGDirectDisplayID
    ) -> CGError {
        guard displayID == id, writeSucceeds else {
            return .failure
        }
        if appliesWrites {
            current = formula
        }
        return .success
    }
}

private extension TransferFormula {
    static let identity = TransferFormula(
        redMin: 0,
        redMax: 1,
        redGamma: 1,
        greenMin: 0,
        greenMax: 1,
        greenGamma: 1,
        blueMin: 0,
        blueMax: 1,
        blueGamma: 1
    )
}
