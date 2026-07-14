import Combine
import ServiceManagement

@MainActor
final class LaunchAtLoginController: ObservableObject {
    @Published private(set) var isEnabled = false
    @Published private(set) var message: String?

    init(refreshImmediately: Bool = true) {
        if refreshImmediately {
            refresh()
        }
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            message = nil
        } catch {
            message = "Не удалось изменить запуск при входе: \(error.localizedDescription)"
        }

        refresh()
    }

    func refresh() {
        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            message = nil
        case .requiresApproval:
            isEnabled = false
            message = "Разрешите запуск в Системных настройках → Основные → Объекты входа."
        case .notFound, .notRegistered:
            isEnabled = false
            message = nil
        @unknown default:
            isEnabled = false
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
