import XCTest
import AppKit
@testable import Polumrak

final class DimmingCurveTests: XCTestCase {
    func testZeroLevelLeavesImageUntouched() {
        XCTAssertEqual(DimmingCurve.stops(for: 0), 0, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.transmission(for: 0), 1, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: 0), 0, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.remainingLightPercent(for: 0), 100)
    }

    func testOneStopHalvesLight() {
        XCTAssertEqual(DimmingCurve.stops(for: 0.2), 1, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.transmission(for: 0.2), 0.5, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: 0.2), 0.5, accuracy: 0.000_001)
    }

    func testMaximumNeverProducesBlackScreen() {
        XCTAssertEqual(DimmingCurve.stops(for: 1), 5, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.transmission(for: 1), 0.03125, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: 1), 0.96875, accuracy: 0.000_001)
        XCTAssertLessThan(DimmingCurve.overlayAlpha(for: 1), 1)
    }

    func testCurveIsMonotonic() {
        let samples = stride(from: 0.0, through: 1.0, by: 0.01)
            .map(DimmingCurve.overlayAlpha(for:))

        for (left, right) in zip(samples, samples.dropFirst()) {
            XCTAssertLessThanOrEqual(left, right)
        }
    }

    func testInvalidValuesAreClampedSafely() {
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: -.infinity), 0, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: -10), 0, accuracy: 0.000_001)
        XCTAssertEqual(DimmingCurve.overlayAlpha(for: .nan), 0, accuracy: 0.000_001)
        XCTAssertEqual(
            DimmingCurve.overlayAlpha(for: .infinity),
            DimmingCurve.overlayAlpha(for: 1),
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            DimmingCurve.overlayAlpha(for: 10),
            DimmingCurve.overlayAlpha(for: 1),
            accuracy: 0.000_001
        )
    }
}

final class OverlayWindowConfigurationTests: XCTestCase {
    func testOverlayUsesPersistentAllSpacesConfiguration() {
        XCTAssertEqual(
            OverlayWindowConfiguration.transitionLevel.rawValue,
            NSWindow.Level.screenSaver.rawValue
        )
        XCTAssertEqual(
            OverlayWindowConfiguration.controlsPresentedLevel.rawValue,
            NSWindow.Level.mainMenu.rawValue - 1
        )
        XCTAssertLessThan(
            OverlayWindowConfiguration.controlsPresentedLevel.rawValue,
            NSWindow.Level.mainMenu.rawValue
        )

        let behavior = OverlayWindowConfiguration.collectionBehavior
        XCTAssertTrue(behavior.contains(.canJoinAllSpaces))
        XCTAssertTrue(behavior.contains(.canJoinAllApplications))
        XCTAssertTrue(behavior.contains(.fullScreenAuxiliary))
        XCTAssertTrue(behavior.contains(.fullScreenDisallowsTiling))
        XCTAssertTrue(behavior.contains(.stationary))
        XCTAssertTrue(behavior.contains(.ignoresCycle))
    }
}

@MainActor
final class DimmingControllerRegressionTests: XCTestCase {
    func testWhitePointToggleAndOtherNormalizedSettersDoNotRecurse() {
        let suiteName = "app.polumrak.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let controller = DimmingController(
            defaults: defaults,
            startImmediately: false
        )

        defer {
            controller.shutdown()
            defaults.removePersistentDomain(forName: suiteName)
        }

        controller.setWhitePointEnabledByUser(true)
        XCTAssertTrue(controller.isEnabled)
        XCTAssertEqual(controller.whitePointStrength, 0.25, accuracy: 0.000_001)
        XCTAssertTrue(defaults.bool(forKey: "dimming.isEnabled"))
        XCTAssertEqual(
            defaults.double(forKey: "dimming.whitePointStrength"),
            0.25,
            accuracy: 0.000_001
        )

        controller.setWhitePointEnabledByUser(false)
        XCTAssertEqual(controller.whitePointStrength, 0.0, accuracy: 0.000_001)
        XCTAssertEqual(
            defaults.double(forKey: "dimming.whitePointStrength"),
            0.0,
            accuracy: 0.000_001
        )

        controller.whitePointStrength = 0.02
        XCTAssertEqual(controller.whitePointStrength, 0.05, accuracy: 0.000_001)
        XCTAssertEqual(
            defaults.double(forKey: "dimming.whitePointStrength"),
            0.05,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            defaults.double(forKey: "dimming.preferredWhitePointStrength"),
            0.05,
            accuracy: 0.000_001
        )

        controller.seamlessModeEnabled = true
        XCTAssertTrue(controller.seamlessModeEnabled)
        XCTAssertTrue(defaults.bool(forKey: "dimming.seamlessModeEnabled"))

        defaults.set(0.73, forKey: "dimming.level")
        controller.dimmingLevel = .nan
        XCTAssertEqual(controller.dimmingLevel, 0.0, accuracy: 0.000_001)
        XCTAssertNotNil(defaults.object(forKey: "dimming.level"))
        XCTAssertEqual(
            defaults.double(forKey: "dimming.level"),
            0.0,
            accuracy: 0.000_001
        )

        controller.scheduleStartMinutes = -1
        XCTAssertEqual(controller.scheduleStartMinutes, 23 * 60 + 59)
        XCTAssertEqual(defaults.integer(forKey: "schedule.startMinutes"), 23 * 60 + 59)

        defaults.set(123, forKey: "schedule.endMinutes")
        controller.scheduleEndMinutes = NightSchedule.minutesPerDay
        XCTAssertEqual(controller.scheduleEndMinutes, 0)
        XCTAssertNotNil(defaults.object(forKey: "schedule.endMinutes"))
        XCTAssertEqual(defaults.integer(forKey: "schedule.endMinutes"), 0)
    }
}
