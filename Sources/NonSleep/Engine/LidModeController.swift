import Foundation
import NonSleepCore
import NonSleepSystem

/// The individual system steps behind lid mode, split out so their order can be verified.
@MainActor
public protocol LidModeSteps {
    func recordJournal() throws
    func installRestoreAgent() throws
    func startWatchdog(watching pid: pid_t) throws
    func setSleepDisabled(_ disabled: Bool) throws
    func stopWatchdog()
    func removeRestoreAgent() throws
    func clearJournal() throws
    func restoreIfNeeded() throws
    func isHelperInstalled() -> Bool
    func installHelper() async throws
}

/// Lays down every recovery path before disabling sleep, and removes them only after sleep is back on.
public struct LidModeController: LidControlling {
    let steps: any LidModeSteps
    let ownPID: pid_t

    public init(steps: any LidModeSteps, ownPID: pid_t = getpid()) {
        self.steps = steps
        self.ownPID = ownPID
    }

    public func enable() throws {
        try steps.recordJournal()
        var attemptedSleepChange = false
        do {
            try steps.installRestoreAgent()
            try steps.startWatchdog(watching: ownPID)
            attemptedSleepChange = true
            try steps.setSleepDisabled(true)
        } catch {
            // pmset can fail after applying the change, so put sleep back first and keep the safety net
            // whenever that cannot be confirmed. If a removal fails afterwards, the journal marker makes the
            // next launch's restoreIfNeeded() finish the cleanup; the original error is the one to report.
            if attemptedSleepChange, (try? steps.setSleepDisabled(false)) == nil {
                throw error
            }
            steps.stopWatchdog()
            try? steps.removeRestoreAgent()
            try? steps.clearJournal()
            throw error
        }
    }

    public func disable() throws {
        try steps.setSleepDisabled(false)
        steps.stopWatchdog()
        try steps.removeRestoreAgent()
        try steps.clearJournal()
    }

    public func restoreIfNeeded() throws {
        try steps.restoreIfNeeded()
    }

    public func isHelperInstalled() -> Bool {
        steps.isHelperInstalled()
    }

    public func installHelper() async throws {
        try await steps.installHelper()
    }
}

public struct SystemLidSteps: LidModeSteps {
    let controller: LidSleepController
    let watchdog: LidWatchdog
    let agent: LidRestoreAgent
    let journal: LidRestoreJournal

    public init(
        controller: LidSleepController = LidSleepController(),
        stateDirectory: URL = LidRestoreJournal.defaultDirectory,
        agent: LidRestoreAgent = LidRestoreAgent()
    ) {
        let watchdog = LidWatchdog(stateDirectory: stateDirectory)
        self.controller = controller
        self.watchdog = watchdog
        self.agent = agent
        self.journal = LidRestoreJournal(
            directory: stateDirectory, controller: controller, watchdog: watchdog, agent: agent
        )
    }

    public func recordJournal() throws { try journal.record() }
    public func installRestoreAgent() throws { try agent.install() }
    public func startWatchdog(watching pid: pid_t) throws { try watchdog.start(watching: pid) }
    public func setSleepDisabled(_ disabled: Bool) throws { try controller.setSleepDisabled(disabled) }
    public func stopWatchdog() { watchdog.stop() }
    public func removeRestoreAgent() throws { try agent.remove() }
    public func clearJournal() throws { try journal.clear() }
    public func restoreIfNeeded() throws { try journal.restoreIfNeeded() }
    public func isHelperInstalled() -> Bool { controller.isHelperInstalled() }
    public func installHelper() async throws { try await controller.installHelper() }
}
