import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard AppInstanceLock.shared.isPrimary else {
            NSApplication.shared.terminate(nil)
            return
        }
        _ = NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard AppInstanceLock.shared.isPrimary else { return }
        DimmingController.shared.shutdown()
    }
}
