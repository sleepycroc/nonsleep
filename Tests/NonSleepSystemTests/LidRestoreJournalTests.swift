import Foundation
import Testing
@testable import NonSleepSystem

@Suite struct LidRestoreJournalTests {
    struct Fixture {
        let directory: URL
        let runner: FakeCommandRunner
        let watchdog: LidWatchdog
        let agent: LidRestoreAgent
        let journal: LidRestoreJournal

        init(sleepDisabled: String = "1", sudoStatus: Int32 = 0) throws {
            directory = try makeTemporaryDirectory()
            runner = FakeCommandRunner { call in
                if call.executable == "/usr/bin/pmset" {
                    return CommandResult(status: 0, stdout: " SleepDisabled\t\t\(sleepDisabled)\n")
                }
                return CommandResult(status: sudoStatus)
            }
            watchdog = LidWatchdog(stateDirectory: directory, restoreCommand: "/usr/bin/true")
            agent = LidRestoreAgent(directory: directory.appendingPathComponent("LaunchAgents"))
            journal = LidRestoreJournal(
                directory: directory,
                controller: LidSleepController(runner: runner, user: "alice"),
                watchdog: watchdog,
                agent: agent
            )
        }

        func cleanUp() {
            watchdog.stop()
            try? FileManager.default.removeItem(at: directory)
        }
    }

    @Test func recordAndClearToggleTheMarker() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }

        try fixture.journal.record()
        #expect(fixture.journal.isRecorded)
        try fixture.journal.clear()
        #expect(!fixture.journal.isRecorded)
        try fixture.journal.clear()
    }

    @Test func restoresSleepAndCleansUpAfterACrash() throws {
        let fixture = try Fixture(sleepDisabled: "1")
        defer { fixture.cleanUp() }
        try fixture.journal.record()
        try fixture.agent.install()

        #expect(try fixture.journal.restoreIfNeeded())

        #expect(fixture.runner.calls == [
            .init(executable: "/usr/bin/pmset", arguments: ["-g"]),
            .init(executable: "/usr/bin/sudo", arguments: ["-n", "/usr/bin/pmset", "-a", "disablesleep", "0"]),
        ])
        #expect(!fixture.journal.isRecorded)
        #expect(!fixture.agent.isInstalled)
    }

    @Test func leavesSleepAloneWhenItIsAlreadyEnabled() throws {
        let fixture = try Fixture(sleepDisabled: "0")
        defer { fixture.cleanUp() }
        try fixture.journal.record()

        #expect(try !fixture.journal.restoreIfNeeded())

        #expect(fixture.runner.calls.map(\.executable) == ["/usr/bin/pmset"])
        #expect(!fixture.journal.isRecorded)
    }

    @Test func withoutAMarkerItOnlyCleansLeftovers() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.agent.install()
        let app = try spawnStandInApp()
        defer { kill(app, SIGKILL) }
        let leftover = try fixture.watchdog.start(watching: app)

        #expect(try !fixture.journal.restoreIfNeeded())

        #expect(fixture.runner.calls.isEmpty)
        #expect(!fixture.agent.isInstalled)
        #expect(!isAlive(leftover))
        #expect(fixture.watchdog.runningPID() == nil)
    }

    @Test func failedRestoreKeepsEverySafeguard() throws {
        let fixture = try Fixture(sleepDisabled: "1", sudoStatus: 1)
        defer { fixture.cleanUp() }
        try fixture.journal.record()
        try fixture.agent.install()

        #expect(throws: LidSleepError.self) { try fixture.journal.restoreIfNeeded() }

        #expect(fixture.journal.isRecorded)
        #expect(fixture.agent.isInstalled)
    }
}
