import Observation
import ServiceManagement

@MainActor
@Observable
final class LoginItem {
    private(set) var status = SMAppService.mainApp.status
    private(set) var hasFailed = false

    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    func check() {
        status = SMAppService.mainApp.status
    }

    func set(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            hasFailed = false
        } catch {
            hasFailed = true
        }
        check()
        if needsApproval { hasFailed = false }
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
