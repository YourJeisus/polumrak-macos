import Foundation

/// Splits the requested light transmission between the display transfer
/// curve and the fail-open window overlay.
struct DimmingPlan: Equatable {
    static let maximumDisplayStrength = 0.55
    static let maximumOverlayAlpha = 0.975
    static let disabled = DimmingPlan(displayStrength: 0.0, overlayAlpha: 0.0)

    let displayStrength: Double
    let overlayAlpha: Double

    var displayTransmission: Double { 1.0 - displayStrength }
    var overlayTransmission: Double { 1.0 - overlayAlpha }
    var totalTransmission: Double { displayTransmission * overlayTransmission }

    var fallbackOverlayAlpha: Double {
        min(1.0 - totalTransmission, Self.maximumOverlayAlpha)
    }

    static func make(
        isEnabled: Bool,
        dimmingLevel: Double,
        whitePointStrength: Double,
        seamlessModeEnabled: Bool
    ) -> DimmingPlan {
        guard isEnabled else { return .disabled }

        let baseTransmission = DimmingCurve.transmission(for: dimmingLevel)
        let whitePoint = clamped(
            whitePointStrength,
            range: 0.0...maximumDisplayStrength
        )

        guard seamlessModeEnabled else {
            return DimmingPlan(
                displayStrength: whitePoint,
                overlayAlpha: 1.0 - baseTransmission
            )
        }

        let targetTransmission = baseTransmission * (1.0 - whitePoint)
        let minimumDisplayTransmission = 1.0 - maximumDisplayStrength
        // Split attenuation evenly in optical stops. The overlay must never
        // disappear entirely: macOS can accept and read back a transfer curve
        // without applying it to the physical display pipeline.
        let displayTransmission = max(
            sqrt(targetTransmission),
            minimumDisplayTransmission
        )
        let overlayTransmission = targetTransmission / displayTransmission

        return DimmingPlan(
            displayStrength: 1.0 - displayTransmission,
            overlayAlpha: 1.0 - overlayTransmission
        )
    }

    private static func clamped(
        _ value: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

enum DimmingApplicationOrder: Equatable {
    case displayFirst
    case overlayFirst
}

enum SeamlessModeStatus: Equatable {
    case inactive
    case applied
    case fallback
}

enum DimmingTransition {
    static func applicationOrder(
        from current: DimmingPlan,
        to target: DimmingPlan
    ) -> DimmingApplicationOrder {
        let brightnessCeiling = max(
            current.totalTransmission,
            target.totalTransmission
        ) + 0.000_001
        let displayFirstIntermediate = target.displayTransmission
            * current.overlayTransmission
        let overlayFirstIntermediate = current.displayTransmission
            * target.overlayTransmission

        if displayFirstIntermediate <= brightnessCeiling,
           overlayFirstIntermediate > brightnessCeiling {
            return .displayFirst
        }
        if overlayFirstIntermediate <= brightnessCeiling,
           displayFirstIntermediate > brightnessCeiling {
            return .overlayFirst
        }

        return displayFirstIntermediate <= overlayFirstIntermediate
            ? .displayFirst
            : .overlayFirst
    }
}

@MainActor
enum DimmingFailureRecovery {
    struct Outcome: Equatable {
        let plan: DimmingPlan
        let displayRestored: Bool
    }

    static func recover(
        target: DimmingPlan,
        setOverlayAlpha: (Double) -> Void,
        restoreDisplay: () -> Bool,
        forceRestoreDisplay: () -> Bool
    ) -> Outcome {
        let fallbackAlpha = target.fallbackOverlayAlpha

        // Cover the screen before restoring a rejected display curve. A
        // seamless plan can have less overlay of its own, so doing this in the
        // opposite order would briefly expose more brightness.
        setOverlayAlpha(fallbackAlpha)
        var displayRestored = restoreDisplay()
        if !displayRestored {
            displayRestored = forceRestoreDisplay()
        }

        return Outcome(
            plan: DimmingPlan(
                displayStrength: 0.0,
                overlayAlpha: fallbackAlpha
            ),
            displayRestored: displayRestored
        )
    }
}
