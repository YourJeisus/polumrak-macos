import AppKit
import Combine
import Foundation

@MainActor
final class DimmingController: ObservableObject {
    static let shared = DimmingController()

    @Published var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Keys.isEnabled)
            applyEffectsImmediately()
        }
    }

    @Published var dimmingLevel: Double {
        didSet {
            let normalizedValue = Self.sanitized(dimmingLevel, range: 0.0...1.0)
            guard dimmingLevel == normalizedValue else {
                dimmingLevel = normalizedValue
                return
            }
            defaults.set(dimmingLevel, forKey: Keys.dimmingLevel)
            scheduleEffectsUpdate()
        }
    }

    @Published var whitePointStrength: Double {
        didSet {
            let normalizedValue = Self.normalizedWhitePointStrength(whitePointStrength)
            guard whitePointStrength == normalizedValue else {
                whitePointStrength = normalizedValue
                return
            }
            defaults.set(whitePointStrength, forKey: Keys.whitePointStrength)
            if whitePointStrength > 0.0001 {
                preferredWhitePointStrength = whitePointStrength
                defaults.set(
                    preferredWhitePointStrength,
                    forKey: Keys.preferredWhitePointStrength
                )
            }
            scheduleEffectsUpdate()
        }
    }

    @Published var seamlessModeEnabled: Bool {
        didSet {
            defaults.set(
                seamlessModeEnabled,
                forKey: Keys.seamlessModeEnabled
            )
            applyEffectsImmediately()
        }
    }

    @Published var scheduleEnabled: Bool {
        didSet {
            defaults.set(scheduleEnabled, forKey: Keys.scheduleEnabled)
            scheduleConfigurationChanged()
        }
    }

    @Published var scheduleStartMinutes: Int {
        didSet {
            let normalizedValue = Self.normalizedMinutes(scheduleStartMinutes)
            guard scheduleStartMinutes == normalizedValue else {
                scheduleStartMinutes = normalizedValue
                return
            }
            defaults.set(scheduleStartMinutes, forKey: Keys.scheduleStartMinutes)
            scheduleConfigurationChanged()
        }
    }

    @Published var scheduleEndMinutes: Int {
        didSet {
            let normalizedValue = Self.normalizedMinutes(scheduleEndMinutes)
            guard scheduleEndMinutes == normalizedValue else {
                scheduleEndMinutes = normalizedValue
                return
            }
            defaults.set(scheduleEndMinutes, forKey: Keys.scheduleEndMinutes)
            scheduleConfigurationChanged()
        }
    }

    @Published private(set) var whitePointStatus: WhitePointController.Result = .off
    @Published private(set) var seamlessModeStatus: SeamlessModeStatus = .inactive

    let launchAtLogin: LaunchAtLoginController

    var remainingLightPercent: Int {
        DimmingCurve.remainingLightPercent(for: dimmingLevel)
    }

    var exposureStops: Double {
        DimmingCurve.stops(for: dimmingLevel)
    }

    var isActuallyDimming: Bool {
        isEnabled && (dimmingLevel > 0.001 || whitePointStrength > 0.0001)
    }

    var isWhitePointEnabled: Bool {
        whitePointStrength > 0.0001
    }

    var emergencyHotKeyAvailable: Bool {
        hotKey?.isRegistered ?? false
    }

    var schedule: NightSchedule {
        NightSchedule(
            startMinutes: scheduleStartMinutes,
            endMinutes: scheduleEndMinutes
        )
    }

    private enum Keys {
        static let isEnabled = "dimming.isEnabled"
        static let dimmingLevel = "dimming.level"
        static let whitePointStrength = "dimming.whitePointStrength"
        static let preferredWhitePointStrength = "dimming.preferredWhitePointStrength"
        static let seamlessModeEnabled = "dimming.seamlessModeEnabled"
        static let scheduleEnabled = "schedule.isEnabled"
        static let scheduleStartMinutes = "schedule.startMinutes"
        static let scheduleEndMinutes = "schedule.endMinutes"
    }

    private let defaults: UserDefaults
    private let overlayManager: OverlayManager
    private let whitePointController: WhitePointController
    private var scheduleTimer: Timer?
    private var clockObservers: [NSObjectProtocol] = []
    private var scheduleGate = ScheduleGate()
    private var displayRefreshTask: Task<Void, Never>?
    private var effectsUpdateTask: Task<Void, Never>?
    private var hotKey: EmergencyHotKey?
    private var preferredWhitePointStrength: Double
    private var hasStarted = false
    private var appliedPlan = DimmingPlan.disabled

    init(
        defaults: UserDefaults = .standard,
        startImmediately: Bool = true
    ) {
        let initialWhitePointStrength = Self.normalizedWhitePointStrength(
            defaults.object(forKey: Keys.whitePointStrength) as? Double ?? 0.0
        )
        let storedPreferredWhitePointStrength = Self.normalizedWhitePointStrength(
            defaults.object(forKey: Keys.preferredWhitePointStrength) as? Double
                ?? max(initialWhitePointStrength, 0.25)
        )

        self.defaults = defaults
        self.isEnabled = defaults.object(forKey: Keys.isEnabled) as? Bool ?? false
        self.dimmingLevel = Self.sanitized(
            defaults.object(forKey: Keys.dimmingLevel) as? Double ?? 0.56,
            range: 0.0...1.0
        )
        self.whitePointStrength = initialWhitePointStrength
        self.seamlessModeEnabled = defaults.object(
            forKey: Keys.seamlessModeEnabled
        ) as? Bool ?? false
        self.scheduleEnabled = defaults.object(forKey: Keys.scheduleEnabled) as? Bool ?? false
        self.scheduleStartMinutes = Self.normalizedMinutes(
            defaults.object(forKey: Keys.scheduleStartMinutes) as? Int ?? 21 * 60
        )
        self.scheduleEndMinutes = Self.normalizedMinutes(
            defaults.object(forKey: Keys.scheduleEndMinutes) as? Int ?? 7 * 60
        )
        self.overlayManager = OverlayManager(startImmediately: startImmediately)
        self.whitePointController = WhitePointController(
            defaults: defaults,
            recoverIfNeeded: false
        )
        self.launchAtLogin = LaunchAtLoginController(
            refreshImmediately: startImmediately
        )
        self.preferredWhitePointStrength = storedPreferredWhitePointStrength > 0.0001
            ? storedPreferredWhitePointStrength
            : 0.25
        defaults.set(initialWhitePointStrength, forKey: Keys.whitePointStrength)
        defaults.set(
            self.preferredWhitePointStrength,
            forKey: Keys.preferredWhitePointStrength
        )

        if startImmediately {
            start()
        }
    }

    func selectPreset(_ level: Double) {
        scheduleGate.resume()
        dimmingLevel = level
        isEnabled = true
    }

    func setWhitePointEnabledByUser(_ enabled: Bool) {
        if enabled {
            if !isWhitePointEnabled {
                whitePointStrength = preferredWhitePointStrength
            }
            if !isEnabled {
                setEnabledByUser(true)
            }
        } else {
            whitePointStrength = 0.0
        }
    }

    func setEnabledByUser(_ enabled: Bool) {
        if enabled {
            scheduleGate.resume()
        } else if scheduleEnabled {
            let now = Date()
            scheduleGate.pause(
                at: schedule.isActive(at: now),
                until: schedule.nextBoundary(after: now)
            )
        }
        isEnabled = enabled
    }

    func disableImmediately() {
        if scheduleEnabled {
            let now = Date()
            scheduleGate.pause(
                at: schedule.isActive(at: now),
                until: schedule.nextBoundary(after: now)
            )
        }
        isEnabled = false
        overlayManager.hideImmediately()
        let displayRestored = whitePointController.restoreAll()
            || whitePointController.forceRestoreColorSync()
        whitePointStatus = displayRestored ? .off : .restoreFailed
        seamlessModeStatus = .inactive
        appliedPlan = .disabled
    }

    func shutdown() {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        displayRefreshTask?.cancel()
        effectsUpdateTask?.cancel()
        effectsUpdateTask = nil
        overlayManager.hideImmediately()
        overlayManager.stop()
        let displayRestored = whitePointController.restoreAll()
            || whitePointController.forceRestoreColorSync()
        whitePointStatus = displayRestored ? .off : .restoreFailed
        seamlessModeStatus = .inactive
        appliedPlan = .disabled
        for observer in clockObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        clockObservers.removeAll()
    }

    func terminateApplication() {
        shutdown()
        NSApplication.shared.terminate(nil)
    }

    func setControlsPresented(_ isPresented: Bool) {
        overlayManager.setControlsPresented(isPresented)
    }

    private func start() {
        guard !hasStarted else { return }

        if scheduleEnabled {
            isEnabled = schedule.isActive(at: Date())
        }

        if whitePointController.hasPendingRecovery {
            let targetPlan = requestedPlan()
            if isEnabled {
                let fallbackPlan = DimmingPlan(
                    displayStrength: 0.0,
                    overlayAlpha: targetPlan.fallbackOverlayAlpha
                )
                overlayManager.setOverlayAlpha(fallbackPlan.overlayAlpha)
                appliedPlan = fallbackPlan
            }
            whitePointController.recoverInterruptedChanges()
        }

        hasStarted = true

        hotKey = EmergencyHotKey {
            Task { @MainActor in
                DimmingController.shared.disableImmediately()
            }
        }

        overlayManager.onDisplayEnvironmentChanged = { [weak self] in
            self?.handleDisplayEnvironmentChange()
        }

        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateSchedule()
            }
        }
        scheduleTimer?.tolerance = 5

        let clockNotifications: [Notification.Name] = [
            .NSSystemClockDidChange,
            .NSSystemTimeZoneDidChange,
            .NSCalendarDayChanged
        ]
        clockObservers = clockNotifications.map { name in
            NotificationCenter.default.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    if name == .NSSystemTimeZoneDidChange {
                        self?.handleTimeZoneChange()
                    } else {
                        self?.evaluateSchedule(force: true)
                    }
                }
            }
        }

        if scheduleEnabled {
            evaluateSchedule(force: true)
        } else {
            applyEffects()
        }
    }

    private func applyEffects() {
        guard hasStarted else { return }

        let targetPlan = requestedPlan()
        let order = DimmingTransition.applicationOrder(
            from: appliedPlan,
            to: targetPlan
        )

        if order == .overlayFirst {
            overlayManager.setOverlayAlpha(targetPlan.overlayAlpha)
        }

        let result = whitePointController.apply(
            strength: targetPlan.displayStrength
        )

        switch result {
        case .off, .applied:
            if order == .displayFirst {
                overlayManager.setOverlayAlpha(targetPlan.overlayAlpha)
            }
            appliedPlan = targetPlan
            whitePointStatus = result
            seamlessModeStatus = isEnabled && seamlessModeEnabled
                ? .applied
                : .inactive

        case .unavailable, .restoreFailed:
            let recovery = DimmingFailureRecovery.recover(
                target: targetPlan,
                setOverlayAlpha: overlayManager.setOverlayAlpha,
                restoreDisplay: whitePointController.restoreAll,
                forceRestoreDisplay: whitePointController.forceRestoreColorSync
            )
            appliedPlan = recovery.plan
            whitePointStatus = recovery.displayRestored ? result : .restoreFailed
            seamlessModeStatus = isEnabled && seamlessModeEnabled
                ? .fallback
                : .inactive
        }
    }

    private func applyEffectsImmediately() {
        effectsUpdateTask?.cancel()
        effectsUpdateTask = nil
        applyEffects()
    }

    private func scheduleEffectsUpdate() {
        guard hasStarted, effectsUpdateTask == nil else { return }

        effectsUpdateTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(25))
            guard !Task.isCancelled, let self else { return }
            self.effectsUpdateTask = nil
            self.applyEffects()
        }
    }

    private func requestedPlan() -> DimmingPlan {
        DimmingPlan.make(
            isEnabled: isEnabled,
            dimmingLevel: dimmingLevel,
            whitePointStrength: whitePointStrength,
            seamlessModeEnabled: seamlessModeEnabled
        )
    }

    private func scheduleConfigurationChanged() {
        guard hasStarted else { return }

        if scheduleEnabled {
            scheduleGate.reset()
            evaluateSchedule(force: true)
        } else {
            scheduleGate.reset()
        }
    }

    private func evaluateSchedule(force: Bool = false) {
        guard scheduleEnabled else { return }

        let now = Date()
        let active = schedule.isActive(at: now)
        if let desiredState = scheduleGate.desiredEnabledState(
            for: active,
            at: now,
            force: force
        ) {
            isEnabled = desiredState
        }
    }

    private func handleTimeZoneChange() {
        guard scheduleEnabled else { return }

        let now = Date()
        scheduleGate.updatePauseDeadline(schedule.nextBoundary(after: now))
        evaluateSchedule(force: true)
    }

    private func handleDisplayEnvironmentChange() {
        applyEffects()
        displayRefreshTask?.cancel()
        displayRefreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }

            // Display topology can settle in more than one pass after wake or
            // hot-plug. This delayed reconciliation is never used for Spaces.
            self.overlayManager.rebuildWindows()
            self.applyEffects()
            self.evaluateSchedule()
        }
    }

    private static func normalizedMinutes(_ value: Int) -> Int {
        let remainder = value % NightSchedule.minutesPerDay
        return remainder >= 0 ? remainder : remainder + NightSchedule.minutesPerDay
    }

    private static func sanitized(
        _ value: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private static func normalizedWhitePointStrength(_ value: Double) -> Double {
        let sanitizedValue = sanitized(value, range: 0.0...0.55)
        if sanitizedValue > 0.0001, sanitizedValue < 0.05 {
            return 0.05
        }
        return sanitizedValue
    }
}
