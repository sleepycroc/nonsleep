import Foundation
import Testing
@testable import NonSleepSystem

/// Starts `/bin/sleep 300` orphaned to launchd, so killing it leaves no zombie that could stall `caffeinate -w`.
func spawnStandInApp() throws -> pid_t {
    let result = try ProcessCommandRunner().run(
        "/bin/sh",
        ["-c", "/bin/sleep 300 </dev/null >/dev/null 2>&1 & echo $!"]
    )
    let pid = pid_t(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
    return try #require(pid)
}

@Suite struct LidWatchdogTests {
    @Test func runsRestoreCommandAfterTheAppIsKilled() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let marker = directory.appendingPathComponent("restored")
        let app = try spawnStandInApp()
        defer { kill(app, SIGKILL) }
        let watchdog = LidWatchdog(stateDirectory: directory, restoreCommand: "/usr/bin/touch \(marker.path.shellQuoted)")

        let pid = try watchdog.start(watching: app)
        defer { watchdog.stop() }
        #expect(getsid(pid) == pid)
        #expect(getpgid(pid) != getpgrp())
        #expect(watchdog.runningPID() == pid)

        kill(app, SIGKILL)

        #expect(await waitForFile(marker, timeout: 15))
    }

    @Test func stopKillsTheWatchdogAndItsChildren() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = try spawnStandInApp()
        defer { kill(app, SIGKILL) }
        let watchdog = LidWatchdog(stateDirectory: directory, restoreCommand: "/usr/bin/true")

        let pid = try watchdog.start(watching: app)
        watchdog.stop()

        #expect(!isAlive(pid))
        #expect(kill(-pid, 0) == -1)
        #expect(watchdog.runningPID() == nil)
        #expect(!FileManager.default.fileExists(atPath: watchdog.recordURL.path))
        #expect(isAlive(app))
    }

    @Test func stopIgnoresARecordWhosePIDBelongsToAnotherProcess() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = try spawnStandInApp()
        defer { kill(app, SIGKILL) }
        let watchdog = LidWatchdog(stateDirectory: directory)
        try Data("\(app) 1\n".utf8).write(to: watchdog.recordURL)

        #expect(watchdog.runningPID() == nil)
        watchdog.stop()

        #expect(isAlive(app))
        #expect(!FileManager.default.fileExists(atPath: watchdog.recordURL.path))
    }
}
