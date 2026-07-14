import Foundation

/// Maps a friendly 0...1 control onto photographic exposure stops.
/// Each stop halves the emitted light, which keeps useful precision at night.
enum DimmingCurve {
    static let maximumStops = 5.0

    static func stops(for level: Double) -> Double {
        clamped(level) * maximumStops
    }

    static func transmission(for level: Double) -> Double {
        pow(2.0, -stops(for: level))
    }

    static func overlayAlpha(for level: Double) -> Double {
        1.0 - transmission(for: level)
    }

    static func remainingLightPercent(for level: Double) -> Int {
        Int((transmission(for: level) * 100.0).rounded())
    }

    private static func clamped(_ value: Double) -> Double {
        guard !value.isNaN else { return 0.0 }
        if value == .infinity { return 1.0 }
        if value == -.infinity { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }
}
