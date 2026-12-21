import Foundation
import ServiceManagement

@MainActor
final class LoginItem: ObservableObject {
    static let shared = LoginItem()

    private static let firstRunKey = "registeredLoginItemOnFirstRun"

    @Published private(set) var status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?

    var isEnabled: Bool {
        status == .enabled
    }

    var needsApproval: Bool {
        status == .requiresApproval
    }

    private init() {}

    /// Launch at Login starts checked: the first run registers the app once, and after that
    /// the checkbox is entirely up to the user.
    func registerOnFirstRun() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.firstRunKey) else {
            return
        }
        defaults.set(true, forKey: Self.firstRunKey)
        setEnabled(true)
    }

    func setEnabled(_ enabled: Bool) {
        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func refresh() {
        status = SMAppService.mainApp.status
    }
}
