import AppKit
import SwiftUI

struct MenuView: View {
    @ObservedObject var controller: SleepController
    @ObservedObject var loginItem: LoginItem

    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider().padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 12) {
                mainToggle
                hotspotShortcut
                if let error = controller.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)

            if !controller.ruleInstalled {
                Divider().padding(.horizontal, 16)
                passwordSetup
                    .padding(16)
            }

            Divider().padding(.horizontal, 16)

            footer
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .frame(width: 320)
        .onAppear { loginItem.refresh() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AlwaysOn")
                    .font(.title2.weight(.semibold))
                Text(statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: controller.isOn ? "cup.and.heat.waves.fill" : "cup.and.saucer")
                .font(.title2)
                .foregroundStyle(controller.isOn ? Color.accentColor : Color.secondary)
        }
    }

    private var statusText: String {
        guard controller.isOn else {
            return "Off"
        }
        if controller.foundOnAtLaunch {
            return "On (sleep was already disabled at launch)"
        }
        guard let since = controller.onSince else {
            return "On"
        }
        let date: Date.FormatStyle.DateStyle = Calendar.current.isDateInToday(since) ? .omitted : .abbreviated
        return "On since \(since.formatted(date: date, time: .shortened))"
    }

    /// A Toggle with a visible label sizes itself to its content, so a Spacer can't push the
    /// switch to the edge. The label is drawn as a separate Text and the Toggle's own label is
    /// hidden (it is still read by VoiceOver).
    private var mainToggle: some View {
        HStack {
            Text("Stay awake with lid closed")
                .font(.body.weight(.medium))
            Spacer()
            Toggle("Stay awake with lid closed", isOn: Binding(
                get: { controller.isOn },
                // Deferred so the admin password dialog doesn't open in the middle of a view update.
                set: { newValue in Task { @MainActor in controller.setOn(newValue) } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .disabled(controller.isBusy)
    }

    /// Auto-joining a hotspot is a macOS setting that apps can't read or change, so this row
    /// opens the Wi-Fi settings page where the user sets it.
    private var hotspotShortcut: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Autoconnect hotspot")
                Text("Set \u{201C}Ask to join hotspots\u{201D} to Automatic to join your iPhone\u{2019}s hotspot when Wi-Fi drops.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Open") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension")!)
            }
            .help("Open Wi-Fi settings")
        }
    }

    private var passwordSetup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Skip the password prompt?")
                .font(.headline)
            Text("Enter your Mac password once and AlwaysOn will be allowed to turn sleep on and off without asking each time. The password itself is not saved.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                SecureField("Mac password", text: $password)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(savePassword)
                Button("Allow", action: savePassword)
                    .disabled(password.isEmpty || controller.isBusy)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("Launch at Login", isOn: Binding(
                    get: { loginItem.isEnabled || loginItem.needsApproval },
                    set: { loginItem.setEnabled($0) }
                ))
                .toggleStyle(.checkbox)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
            }
            if loginItem.needsApproval {
                Text("Approve AlwaysOn in System Settings › General › Login Items.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let error = loginItem.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func savePassword() {
        guard !password.isEmpty, !controller.isBusy else {
            return
        }
        let entered = password
        password = ""
        Task {
            _ = await controller.installRule(password: entered)
        }
    }
}
