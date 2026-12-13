import Foundation
import Testing
@testable import NonSleep

@MainActor
final class RecordingLidSteps: LidModeSteps {
    var calls: [String] = []
    var failingCalls: Set<String> = []

    private func record(_ call: String) throws {
        calls.append(call)
        if failingCalls.contains(call) { throw FakeFailure() }
    }

    func recordJournal() throws { try record("journal.record") }
    func installRestoreAgent() throws { try record("agent.install") }
    func startWatchdog(watching pid: pid_t) throws { try record("watchdog.start \(pid)") }
    func setSleepDisabled(_ disabled: Bool) throws { try record("sleepDisabled \(disabled)") }
    func stopWatchdog() { calls.append("watchdog.stop") }
    func removeRestoreAgent() throws { try record("agent.remove") }
    func clearJournal() throws { try record("journal.clear") }
    func restoreIfNeeded() throws { try record("restore") }
    func isHelperInstalled() -> Bool { true }
    func installHelper() async throws {}
}

@MainActor
@Suite struct EngineLidModeTests {
    @Test func enableLaysDownTheSafetyNetBeforeDisablingSleep() throws {
        let steps = RecordingLidSteps()

        try LidModeController(steps: steps, ownPID: 123).enable()

        #expect(steps.calls == ["journal.record", "agent.install", "watchdog.start 123", "sleepDisabled true"])
    }

    @Test func disableRestoresSleepBeforeRemovingTheSafetyNet() throws {
        let steps = RecordingLidSteps()

        try LidModeController(steps: steps, ownPID: 123).disable()

        #expect(steps.calls == ["sleepDisabled false", "watchdog.stop", "agent.remove", "journal.clear"])
    }

    @Test func failedEnableRollsBackAndRethrows() {
        let steps = RecordingLidSteps()
        steps.failingCalls = ["sleepDisabled true"]

        #expect(throws: FakeFailure.self) {
            try LidModeController(steps: steps, ownPID: 123).enable()
        }
        #expect(steps.calls == [
            "journal.record", "agent.install", "watchdog.start 123", "sleepDisabled true",
            "sleepDisabled false", "watchdog.stop", "agent.remove", "journal.clear",
        ])
    }

    @Test func failedEnableBeforeTouchingSleepDoesNotResetIt() {
        let steps = RecordingLidSteps()
        steps.failingCalls = ["agent.install"]

        #expect(throws: FakeFailure.self) {
            try LidModeController(steps: steps, ownPID: 123).enable()
        }
        #expect(steps.calls == ["journal.record", "agent.install", "watchdog.stop", "agent.remove", "journal.clear"])
    }

    @Test func failedEnableKeepsTheSafetyNetWhenSleepCannotBeRestored() {
        let steps = RecordingLidSteps()
        steps.failingCalls = ["sleepDisabled true", "sleepDisabled false"]

        #expect(throws: FakeFailure.self) {
            try LidModeController(steps: steps, ownPID: 123).enable()
        }
        #expect(steps.calls == [
            "journal.record", "agent.install", "watchdog.start 123", "sleepDisabled true", "sleepDisabled false",
        ])
    }

    @Test func failedDisableStopsBeforeRemovingTheSafetyNet() {
        let steps = RecordingLidSteps()
        steps.failingCalls = ["sleepDisabled false"]

        #expect(throws: FakeFailure.self) {
            try LidModeController(steps: steps, ownPID: 123).disable()
        }
        #expect(steps.calls == ["sleepDisabled false"])
    }
}
