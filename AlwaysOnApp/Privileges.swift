import AppKit
import Foundation

enum PrivilegeError: LocalizedError {
    case incorrectPassword
    case cancelled
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .incorrectPassword:
            return "Incorrect password."
        case .cancelled:
            return "Cancelled."
        case .failed(let message):
            return message
        }
    }
}

struct CommandResult {
    let status: Int32
    let output: String
}

/// Runs a program to completion, feeding it `input` on stdin and collecting stdout and stderr together.
/// stdin is always a pipe that gets closed, so nothing can block waiting for a terminal.
func runCommand(_ path: String, _ arguments: [String], input: Data? = nil) throws -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments

    let output = Pipe()
    let stdin = Pipe()
    process.standardOutput = output
    process.standardError = output
    process.standardInput = stdin

    try process.run()
    if let input {
        try stdin.fileHandleForWriting.write(contentsOf: input)
    }
    try stdin.fileHandleForWriting.close()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return CommandResult(status: process.terminationStatus,
                         output: String(decoding: data, as: UTF8.self))
}

/// Root access for `pmset -a disablesleep`.
///
/// With the sudoers rule installed, `sudo -n` runs pmset without any prompt. Without it, the
/// standard macOS administrator dialog asks for the password on every change.
enum Privileges {
    static let sudoersPath = "/private/etc/sudoers.d/alwayson"

    static var isRuleInstalled: Bool {
        FileManager.default.fileExists(atPath: sudoersPath)
    }

    @MainActor
    static func setSleepDisabled(_ disabled: Bool) throws {
        let value = disabled ? "1" : "0"
        if isRuleInstalled {
            let result = try runCommand("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", value])
            if result.status == 0 {
                return
            }
            // The rule file exists but sudo didn't accept it; the admin dialog still works.
        }
        try runWithAdminPrompt("/usr/bin/pmset -a disablesleep \(value)")
    }

    /// Installs a sudoers rule that lets this user run exactly `pmset -a disablesleep 0` and
    /// `pmset -a disablesleep 1` as root without a password. The password is only passed to
    /// sudo on stdin for this one call and is never stored.
    static func installRule(password: String) async throws {
        let user = NSUserName()
        guard user.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
            throw PrivilegeError.failed("Can't write a sudoers rule for the user name \"\(user)\".")
        }

        try await Task.detached(priority: .userInitiated) {
            let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1\n"
            let temporary = FileManager.default.temporaryDirectory
                .appendingPathComponent("alwayson-sudoers-\(UUID().uuidString)")
            try rule.write(to: temporary, atomically: true, encoding: .utf8)
            defer { try? FileManager.default.removeItem(at: temporary) }

            // A malformed file in sudoers.d breaks sudo for every command, so validate first.
            let check = try runCommand("/usr/sbin/visudo", ["-cf", temporary.path])
            guard check.status == 0 else {
                throw PrivilegeError.failed("visudo rejected the rule: \(check.output)")
            }

            // -k ignores any cached sudo credentials so the password is really checked.
            let install = try runCommand(
                "/usr/bin/sudo",
                ["-S", "-k", "-p", "", "/usr/bin/install", "-o", "root", "-g", "wheel", "-m", "0440",
                 temporary.path, sudoersPath],
                input: Data((password + "\n").utf8))
            guard install.status == 0 else {
                if install.output.contains("incorrect password") || install.output.contains("Sorry, try again") {
                    throw PrivilegeError.incorrectPassword
                }
                throw PrivilegeError.failed(install.output.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }.value
    }

    @MainActor
    private static func runWithAdminPrompt(_ command: String) throws {
        NSApp.activate(ignoringOtherApps: true)
        let source = "do shell script \"\(command)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else {
            return
        }
        if error[NSAppleScript.errorNumber] as? Int == -128 {
            throw PrivilegeError.cancelled
        }
        let message = error[NSAppleScript.errorMessage] as? String ?? "pmset failed."
        throw PrivilegeError.failed(message)
    }
}

enum PowerSettings {
    /// Reads `SleepDisabled` from `pmset -g`, which persists across restarts.
    static func isSleepDisabled() -> Bool {
        guard let result = try? runCommand("/usr/bin/pmset", ["-g"]) else {
            return false
        }
        for line in result.output.split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            if fields.count >= 2 && fields[0] == "SleepDisabled" {
                return fields[1] == "1"
            }
        }
        return false
    }
}
