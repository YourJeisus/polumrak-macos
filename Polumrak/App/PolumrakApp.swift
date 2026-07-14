import SwiftUI

@main
@MainActor
struct PolumrakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller: DimmingController

    init() {
        if AppInstanceLock.shared.isPrimary {
            _controller = StateObject(wrappedValue: DimmingController.shared)
        } else {
            _controller = StateObject(
                wrappedValue: DimmingController(startImmediately: false)
            )
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(controller: controller)
        } label: {
            Image(systemName: controller.isActuallyDimming ? "moon.fill" : "moon")
                .accessibilityLabel(
                    controller.isActuallyDimming
                        ? "Полумрак: затемнение включено"
                        : "Полумрак: затемнение выключено"
                )
        }
        .menuBarExtraStyle(.window)
    }
}
