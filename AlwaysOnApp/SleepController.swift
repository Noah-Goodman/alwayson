import Foundation

/// Owns the on/off state: `pmset -a disablesleep` keeps the Mac awake with the lid closed, and
/// `caffeinate -i` prevents idle sleep while the lid is open.
@MainActor
final class SleepController: ObservableObject {
    static let shared = SleepController()

    @Published private(set) var isOn: Bool
    @Published private(set) var onSince: Date?
    /// True when sleep was already disabled at launch (for example after a crash or power loss).
    /// The toggle shows it as on, but caffeinate is not running.
    @Published private(set) var foundOnAtLaunch: Bool
    @Published private(set) var ruleInstalled = Privileges.isRuleInstalled
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?

    private var caffeinate: Process?

    private init() {
        let disabled = PowerSettings.isSleepDisabled()
        isOn = disabled
        foundOnAtLaunch = disabled
    }

    func setOn(_ on: Bool) {
        guard !isBusy, on != isOn else {
            return
        }
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil

        do {
            try Privileges.setSleepDisabled(on)
        } catch PrivilegeError.cancelled {
            return
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        isOn = on
        foundOnAtLaunch = false
        if on {
            onSince = Date()
            do {
                try startCaffeinate()
            } catch {
                errorMessage = "Sleep is disabled, but caffeinate didn't start: \(error.localizedDescription)"
            }
        } else {
            onSince = nil
            stopCaffeinate()
        }
    }

    /// Re-enables sleep before the app exits so it's never left disabled without the app running.
    func turnOffForQuit() {
        if isOn {
            try? Privileges.setSleepDisabled(false)
        }
        stopCaffeinate()
    }

    func installRule(password: String) async -> Bool {
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        do {
            try await Privileges.installRule(password: password)
            ruleInstalled = Privileges.isRuleInstalled
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func startCaffeinate() throws {
        stopCaffeinate()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        // -w ends caffeinate if this app dies without cleaning up.
        process.arguments = ["-i", "-w", String(ProcessInfo.processInfo.processIdentifier)]
        try process.run()
        caffeinate = process
    }

    private func stopCaffeinate() {
        guard let process = caffeinate else {
            return
        }
        caffeinate = nil
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
    }
}
