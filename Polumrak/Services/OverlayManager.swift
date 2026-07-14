import AppKit
import CoreGraphics

@MainActor
final class OverlayManager {
    private var windows: [CGDirectDisplayID: OverlayPanel] = [:]
    private var currentAlpha = 0.0
    private var screenObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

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
                window.setFrame(screen.frame, display: true, animate: false)
                window.setDimmingAlpha(currentAlpha)
            } else {
                let window = OverlayPanel(screen: screen)
                windows[displayID] = window
                window.setDimmingAlpha(currentAlpha)
            }
        }
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber)?.uint32Value
    }
}

private final class OverlayPanel: NSPanel {
    private let dimmingView = DimmingOverlayView(frame: .zero)

    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        setFrame(screen.frame, display: false)
        level = .statusBar
        collectionBehavior = [
            .canJoinAllSpaces,
            .canJoinAllApplications,
            .fullScreenAuxiliary,
            .fullScreenDisallowsTiling,
            .stationary,
            .ignoresCycle
        ]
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
        contentView = dimmingView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setDimmingAlpha(_ alpha: Double) {
        dimmingView.dimmingAlpha = CGFloat(alpha)

        if alpha > 0.0001, !isVisible {
            orderFrontRegardless()
        } else if alpha <= 0.0001, isVisible {
            orderOut(nil)
        }
    }
}

private final class DimmingOverlayView: NSView {
    var dimmingAlpha: CGFloat = 0.0 {
        didSet { needsDisplay = true }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor(calibratedWhite: 0.0, alpha: dimmingAlpha).setFill()
        dirtyRect.fill()
    }
}
