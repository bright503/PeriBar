import Combine
import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginController: ObservableObject {
    @Published private(set) var isEnabled = false
    @Published private(set) var statusNote: String?

    init() {
        refreshStatus()
    }

    func refreshStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            statusNote = nil
        case .requiresApproval:
            isEnabled = true
            statusNote = "请在系统设置 → 登录项中允许"
        case .notRegistered, .notFound:
            isEnabled = false
            statusNote = nil
        @unknown default:
            isEnabled = false
            statusNote = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshStatus()
        } catch {
            refreshStatus()
            statusNote = "无法修改登录项（请确认应用已安装到“应用程序”目录）"
        }
    }
}
