import AppKit
import SwiftUI

@main
struct AlwaysOnApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuView(controller: .shared, loginItem: .shared)
        } label: {
            MenuBarIcon(controller: .shared)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarIcon: View {
    @ObservedObject var controller: SleepController

    var body: some View {
        Image(systemName: controller.isOn ? "cup.and.heat.waves.fill" : "cup.and.saucer")
            .accessibilityLabel(controller.isOn ? "AlwaysOn: on" : "AlwaysOn: off")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            LoginItem.shared.registerOnFirstRun()
        }
    }

    // Runs on Quit and on logout/shutdown.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            SleepController.shared.turnOffForQuit()
        }
        return .terminateNow
    }
}
