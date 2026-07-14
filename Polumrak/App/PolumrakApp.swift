import SwiftUI

@main
@MainActor
struct PolumrakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller = DimmingController.shared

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
