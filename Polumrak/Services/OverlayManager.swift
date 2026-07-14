import AppKit
import CoreGraphics

@MainActor
final class OverlayManager {
    private var windows: [CGDirectDisplayID: OverlayPanel] = [:]
    private var currentAlpha = 0.0
    private var screenObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var applicationObservers: [NSObjectProtocol] = []

    var onDisplayEnvironmentChanged: (() -> Void)?

    init(startImmediately: Bool = true) {
        guard startImmediately else { return }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildWindows()
                self?.onDisplayEnvironmentChanged?()
            }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildWindows()
                self?.onDisplayEnvironmentChanged?()
            }
        }

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reassertVisibleWindows()
            }
        }

        applicationObservers = [
            NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.setControlsPresented(true)
                }
            },
            NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.setControlsPresented(false)
                }
            }
        ]

        rebuildWindows()
    }

    func stop() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
            self.spaceObserver = nil
        }
        for observer in applicationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        applicationObservers.removeAll()
        for window in windows.values {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        currentAlpha = 0.0
    }

    func setOverlayAlpha(_ alpha: Double) {
        currentAlpha = min(max(alpha, 0.0), 0.975)

        for window in windows.values {
            window.setDimmingAlpha(currentAlpha)
        }
    }

    func hideImmediately() {
        currentAlpha = 0.0
        for window in windows.values {
            window.setDimmingAlpha(0.0)
        }
    }

    func rebuildWindows() {
        let screens = NSScreen.screens
        let activeIDs = Set(screens.compactMap(Self.displayID(for:)))
        let staleIDs = windows.keys.filter { !activeIDs.contains($0) }

        for displayID in staleIDs {
            guard let window = windows.removeValue(forKey: displayID) else { continue }
            window.orderOut(nil)
            window.close()
        }

        for screen in screens {
            guard let displayID = Self.displayID(for: screen) else { continue }

            if let window = windows[displayID] {
                window.updateFrame(screen.frame)
                window.setDimmingAlpha(currentAlpha)
            } else {
                let window = OverlayPanel(screen: screen)
                windows[displayID] = window
                window.setControlsPresented(NSApplication.shared.isActive)
                window.setDimmingAlpha(currentAlpha)
            }
        }
    }

    private func reassertVisibleWindows() {
        guard currentAlpha > 0.0001 else { return }

        for window in windows.values {
            window.ensureVisible()
        }
    }

    private func setControlsPresented(_ isPresented: Bool) {
        for window in windows.values {
            window.setControlsPresented(isPresented)
        }
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber)?.uint32Value
    }
}

enum OverlayWindowConfiguration {
    // Stay above the Space transition while remaining below the real screen
    // saver and login surfaces.
    static let transitionLevel = NSWindow.Level(
        rawValue: NSWindow.Level.screenSaver.rawValue - 1
    )
    // Keep Polumrak's controls readable whenever its menu bar window is active.
    static let controlsPresentedLevel = NSWindow.Level(
        rawValue: NSWindow.Level.mainMenu.rawValue - 1
    )

    static let collectionBehavior: NSWindow.CollectionBehavior = [
        .canJoinAllSpaces,
        .canJoinAllApplications,
        .fullScreenAuxiliary,
        .fullScreenDisallowsTiling,
        .stationary,
        .ignoresCycle
    ]
}

private final class OverlayPanel: NSPanel {
    private let dimmingView = NSView(frame: .zero)

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        setFrame(screen.frame, display: false)
        level = OverlayWindowConfiguration.transitionLevel
        collectionBehavior = OverlayWindowConfiguration.collectionBehavior
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        canHide = false
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        canBecomeVisibleWithoutLogin = false
        animationBehavior = .none
        isMovable = false
        isMovableByWindowBackground = false
        isExcludedFromWindowsMenu = true
        becomesKeyOnlyIfNeeded = true

        dimmingView.autoresizingMask = [.width, .height]
        dimmingView.frame = NSRect(origin: .zero, size: screen.frame.size)
        dimmingView.wantsLayer = true
        dimmingView.layer?.backgroundColor = NSColor.black.cgColor
        dimmingView.layer?.isOpaque = true
        contentView = dimmingView
        alphaValue = 0.0
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setDimmingAlpha(_ alpha: Double) {
        alphaValue = CGFloat(min(max(alpha, 0.0), 0.975))

        if alpha > 0.0001, !isVisible {
            ensureVisible()
        } else if alpha <= 0.0001, isVisible {
            orderOut(nil)
        }
    }

    func updateFrame(_ frame: NSRect) {
        guard self.frame != frame else { return }
        setFrame(frame, display: false, animate: false)
    }

    func setControlsPresented(_ isPresented: Bool) {
        let targetLevel = isPresented
            ? OverlayWindowConfiguration.controlsPresentedLevel
            : OverlayWindowConfiguration.transitionLevel
        guard level != targetLevel else { return }

        level = targetLevel
        if !isPresented, alphaValue > 0.0001 {
            ensureVisible()
        }
    }

    func ensureVisible() {
        contentView?.displayIfNeeded()
        orderFrontRegardless()
    }
}
