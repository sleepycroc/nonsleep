import Foundation
import Testing
@testable import NonSleepSystem

@Suite struct LidSleepControllerTests {
    @Test(arguments: [
        (" SleepDisabled\t\t0\n", false as Bool?),
        (" SleepDisabled\t\t1\n", true),
        ("System-wide power settings:\n SleepDisabled  1\nCurrently in use:\n sleep 1\n", true),
        ("Currently in use:\n standby              1\n sleep                1\n", nil),
        ("SleepDisabled\t \t0", false),
        ("", nil),
    ])
    func parsesSleepDisabledLine(output: String, expected: Bool?) {
        #expect(LidSleepController.parseSleepDisabled(pmsetOutput: output) == expected)
    }

    @Test func readsSleepDisabledThroughPmset() throws {
        let runner = FakeCommandRunner { _ in CommandResult(status: 0, stdout: " SleepDisabled\t\t1\n") }
        let controller = LidSleepController(runner: runner, user: "alice")

        #expect(try controller.isSleepDisabled())
        #expect(runner.calls == [.init(executable: "/usr/bin/pmset", arguments: ["-g"])])
    }

    @Test func missingSleepDisabledLineThrows() {
        let runner = FakeCommandRunner { _ in CommandResult(status: 0, stdout: " sleep 1\n") }
        let controller = LidSleepController(runner: runner, user: "alice")

        #expect(throws: LidSleepError.sleepDisabledStateUnavailable) { try controller.isSleepDisabled() }
    }

    @Test func setSleepDisabledUsesNonInteractiveSudo() throws {
        let runner = FakeCommandRunner { _ in CommandResult(status: 0) }
        let controller = LidSleepController(runner: runner, user: "alice")

        try controller.setSleepDisabled(true)
        try controller.setSleepDisabled(false)

        #expect(runner.calls.map(\.arguments) == [
            ["-n", "/usr/bin/pmset", "-a", "disablesleep", "1"],
            ["-n", "/usr/bin/pmset", "-a", "disablesleep", "0"],
        ])
        #expect(runner.calls.allSatisfy { $0.executable == "/usr/bin/sudo" })
    }

    @Test func setSleepDisabledSurfacesSudoFailure() {
        let runner = FakeCommandRunner { _ in CommandResult(status: 1, stderr: "sudo: a password is required") }
        let controller = LidSleepController(runner: runner, user: "alice")

        #expect(throws: LidSleepError.self) { try controller.setSleepDisabled(true) }
    }

    @Test func helperInstalledFollowsSudoListStatus() {
        let installed = FakeCommandRunner { _ in CommandResult(status: 0) }
        let missing = FakeCommandRunner { _ in CommandResult(status: 1) }

        #expect(LidSleepController(runner: installed, user: "alice").isHelperInstalled())
        #expect(!LidSleepController(runner: missing, user: "alice").isHelperInstalled())
        #expect(installed.calls == [.init(
            executable: "/usr/bin/sudo",
            arguments: ["-n", "-k", "-l", "/usr/bin/pmset", "-a", "disablesleep", "1"]
        )])
    }

    @Test func installHelperChecksStagesInstallsAndVerifies() async throws {
        let staging = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: staging) }
        let runner = FakeCommandRunner { call in
            if call.executable == "/usr/sbin/visudo" {
                let staged = (try? String(contentsOfFile: call.arguments[1], encoding: .utf8)) ?? ""
                return CommandResult(status: staged.contains("alice ALL=(root) NOPASSWD:") ? 0 : 1)
            }
            return CommandResult(status: 0)
        }
        let controller = LidSleepController(runner: runner, user: "alice", stagingDirectory: staging)

        try await controller.installHelper()

        let calls = runner.calls
        #expect(calls.map(\.executable) == ["/usr/sbin/visudo", "/usr/bin/osascript", "/usr/bin/sudo"])
        let script = calls[1].arguments[1]
        #expect(calls[1].arguments[0] == "-e")
        #expect(script.hasPrefix("do shell script \""))
        #expect(script.hasSuffix("\" with administrator privileges"))
        #expect(!script.contains(calls[0].arguments[1]))
        #expect(script.contains("'alice ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1'"))
        #expect(script.contains("/bin/chmod 0440 '/etc/sudoers.d/.nonsleep.pending'"))
        #expect(script.contains("/bin/mv -f '/etc/sudoers.d/.nonsleep.pending' '/etc/sudoers.d/nonsleep'"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: staging.path).isEmpty)
    }

    @Test func installHelperStopsBeforeAdminPromptWhenVisudoRejects() async throws {
        let staging = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: staging) }
        let runner = FakeCommandRunner { _ in CommandResult(status: 1, stderr: "syntax error") }
        let controller = LidSleepController(runner: runner, user: "alice", stagingDirectory: staging)

        await #expect(throws: LidSleepError.invalidSudoersRule("syntax error")) {
            try await controller.installHelper()
        }
        #expect(runner.calls.map(\.executable) == ["/usr/sbin/visudo"])
    }

    @Test func installHelperFailsWhenRuleIsNotActiveAfterwards() async throws {
        let staging = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: staging) }
        let runner = FakeCommandRunner { call in CommandResult(status: call.executable == "/usr/bin/sudo" ? 1 : 0) }
        let controller = LidSleepController(runner: runner, user: "alice", stagingDirectory: staging)

        await #expect(throws: LidSleepError.helperNotInstalled) { try await controller.installHelper() }
    }

    @Test func installScriptEscapesForAppleScript() {
        let script = LidSleepController.installScript(rule: "a\"b\\c\n")
        #expect(script.contains("'a\\\"b\\\\c'"))
        #expect(script.contains("'%s\\\\n'"))
    }

    @Test func installScriptWritesTheExactRuleAsRoot() throws {
        let rule = try SudoersRule.text(user: "alice")
        let script = LidSleepController.installScript(rule: rule)
        let shell = script
            .dropFirst("do shell script \"".count)
            .dropLast("\" with administrator privileges".count)
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
        let printf = try #require(shell.components(separatedBy: " && ").first { $0.hasPrefix("/usr/bin/printf") })
        let command = printf.components(separatedBy: " > ")[0]
        let output = try ProcessCommandRunner().run("/bin/sh", ["-c", command]).stdout
        #expect(output == rule)
    }
}
