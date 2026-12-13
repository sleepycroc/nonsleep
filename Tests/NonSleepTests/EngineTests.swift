import Foundation
import NonSleepCore
import NonSleepSystem
import Testing
@testable import NonSleep

@MainActor
@Suite struct EngineTests {
    let harness = EngineHarness()

    static func appRule(_ bundleID: String, _ targets: Set<KeepAwakeTarget>) -> Rule {
        Rule(name: bundleID, condition: .appRunning(bundleID: bundleID, displayName: bundleID), targets: targets)
    }

    static func officeHours() throws -> Rule {
        let schedule = try WeeklySchedule(weekdays: Set(1...7), startMinute: 9 * 60, endMinute: 17 * 60)
        return Rule(name: "office", condition: .schedule(schedule), targets: [.system])
    }

    static let process = ProcessIdentity(pid: 4242, startTime: Date(timeIntervalSince1970: 1_000))

    static func processRule() -> Rule {
        Rule(name: "build", condition: .processRunning(process: process, name: "build"), targets: [.system])
    }

    static func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nonsleep-engine-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func harnessStartIsMondayMorning() {
        #expect(EngineHarness.calendar.component(.weekday, from: EngineHarness.start) == 2)
        #expect(EngineHarness.calendar.component(.hour, from: EngineHarness.start) == 8)
    }

    @Test func manualOnHoldsTargetsAndManualOffReleasesThem() throws {
        let engine = harness.startedEngine()

        try engine.manualOn(targets: [.display, .system])
        #expect(harness.assertions.held == [.display, .system])
        #expect(engine.targets == [.display, .system])
        #expect(engine.sources[.display] == [.manual])

        engine.manualOff()
        #expect(harness.assertions.held.isEmpty)
        #expect(engine.manualSession == nil)
        #expect(engine.targets.isEmpty)
    }

    @Test func manualOnWithoutTargetsUsesTheDefaults() throws {
        let engine = harness.startedEngine()
        engine.setManualDefaultTargets([.disk])

        try engine.manualOn()

        #expect(harness.assertions.held == [.disk])
    }

    @Test func manualOffPausesActiveRulesUntilTheActiveSetChanges() throws {
        let first = Self.appRule("com.first", [.system])
        let second = Self.appRule("com.second", [.disk])
        harness.apps.current = ["com.first"]
        let engine = harness.startedEngine(config: NonSleepConfig(rules: [first, second]))
        #expect(harness.assertions.held == [.system])

        try engine.manualOn(targets: [.display])
        engine.manualOff()
        #expect(harness.assertions.held.isEmpty)
        #expect(engine.isAutoPaused)

        harness.apps.emit(["com.first", "com.unrelated"])
        #expect(harness.assertions.held.isEmpty)

        harness.apps.emit(["com.first", "com.second"])
        #expect(!engine.isAutoPaused)
        #expect(harness.assertions.held == [.system, .disk])
    }

    @Test func timerExpiryClearsTheManualSession() throws {
        let engine = harness.startedEngine()

        try engine.manualOn(targets: [.display], timer: .preset(.thirtyMinutes))
        let endsAt = EngineHarness.start.addingTimeInterval(30 * 60)
        #expect(harness.scheduler.scheduledAt == endsAt)

        harness.clock.now = endsAt
        harness.scheduler.fire()

        #expect(engine.manualSession == nil)
        #expect(harness.assertions.held.isEmpty)
        #expect(harness.store.stored?.manual == nil)
        #expect(harness.scheduler.scheduledAt == nil)
    }

    @Test func scheduleTransitionIsScheduledAndRecomputes() throws {
        let engine = harness.startedEngine(config: NonSleepConfig(rules: [try Self.officeHours()]))
        #expect(harness.assertions.held.isEmpty)
        let nine = EngineHarness.start.addingTimeInterval(3_600)
        #expect(harness.scheduler.scheduledAt == nine)

        harness.clock.now = nine
        harness.scheduler.fire()

        #expect(harness.assertions.held == [.system])
        #expect(engine.activeRuleIDs.count == 1)
        #expect(harness.scheduler.scheduledAt == EngineHarness.start.addingTimeInterval(9 * 3_600))
    }

    @Test func wakeUpUsesTheEarlierOfTimerAndScheduleTransition() throws {
        let engine = harness.startedEngine(config: NonSleepConfig(rules: [try Self.officeHours()]))

        try engine.manualOn(targets: [.display], timer: .preset(.thirtyMinutes))

        #expect(harness.scheduler.scheduledAt == EngineHarness.start.addingTimeInterval(30 * 60))
    }

    @Test func processExitDeletesTheRuleAndNotifiesOnce() throws {
        harness.processes.identities[Self.process.pid] = Self.process
        let rule = Self.processRule()
        let engine = harness.startedEngine(config: NonSleepConfig(rules: [rule]))
        #expect(harness.assertions.held == [.system])
        #expect(harness.exits.callbacks.keys.contains(Self.process.pid))

        harness.processes.identities[Self.process.pid] = nil
        let callback = harness.exits.exit(Self.process.pid)
        callback?()

        #expect(engine.rules.isEmpty)
        #expect(harness.notifier.completed == [rule])
        #expect(harness.assertions.held.isEmpty)
        #expect(harness.store.stored?.rules.isEmpty == true)
    }

    @Test func startDropsProcessRulesWhosePidWasReused() {
        harness.processes.identities[Self.process.pid] = ProcessIdentity(
            pid: Self.process.pid, startTime: Date(timeIntervalSince1970: 2_000)
        )
        let kept = Self.appRule("com.kept", [.display])

        let engine = harness.startedEngine(config: NonSleepConfig(rules: [Self.processRule(), kept]))

        #expect(engine.rules == [kept])
        #expect(harness.exits.callbacks.isEmpty)
        #expect(harness.notifier.completed.isEmpty)
        #expect(harness.store.stored?.rules == [kept])
    }

    @Test func lowBatteryBlocksLidModeButKeepsOtherTargets() throws {
        harness.power.current = PowerSnapshot(isOnBattery: true, batteryPercent: 10, thermal: .nominal)
        let engine = harness.startedEngine()

        try engine.manualOn(targets: [.display, .lidClosed])

        #expect(!harness.lid.isEnabled)
        #expect(engine.blockedReason == .lowBattery(percent: 10))
        #expect(engine.targets == [.display])
        #expect(harness.assertions.held == [.display])
    }

    @Test func thermalPressureTurnsActiveLidModeOff() throws {
        let engine = harness.startedEngine()
        try engine.manualOn(targets: [.display, .lidClosed])
        #expect(harness.lid.isEnabled)
        #expect(engine.isLidModeActive)

        harness.power.emit(PowerSnapshot(isOnBattery: false, batteryPercent: 100, thermal: .serious))

        #expect(!harness.lid.isEnabled)
        #expect(!engine.isLidModeActive)
        #expect(engine.blockedReason == .thermal(.serious))
        #expect(harness.assertions.held == [.display])
    }

    @Test func lidFailuresArePublished() throws {
        harness.lid.enableError = FakeFailure()
        let engine = harness.startedEngine()

        try engine.manualOn(targets: [.lidClosed])

        #expect(!engine.isLidModeActive)
        guard case .lidModeFailed = engine.lastError else {
            Issue.record("expected lidModeFailed, got \(String(describing: engine.lastError))")
            return
        }
    }

    @Test func missingHelperIsPublishedInsteadOfEnablingLidMode() async throws {
        harness.lid.helperInstalled = false
        let engine = harness.startedEngine()

        try engine.manualOn(targets: [.lidClosed])
        #expect(engine.lastError == .lidHelperMissing)
        #expect(!harness.log.events.contains("lid.enable"))

        await engine.installLidHelper()
        #expect(engine.isHelperInstalled)
        #expect(engine.isLidModeActive)
    }

    @Test func startRestoresLidModeBeforeTheFirstApply() throws {
        _ = harness.startedEngine(config: NonSleepConfig(manual: ManualSession(targets: [.display])))

        let restore = try #require(harness.log.events.firstIndex(of: "lid.restore"))
        let apply = try #require(harness.log.events.firstIndex(of: "assertions.apply"))
        #expect(restore < apply)
        #expect(harness.apps.isStarted)
        #expect(harness.power.isStarted)
    }

    @Test func startClearsAStoredSessionThatAlreadyExpired() {
        let expired = ManualSession(targets: [.display], endsAt: EngineHarness.start.addingTimeInterval(-60))

        let engine = harness.startedEngine(config: NonSleepConfig(manual: expired))

        #expect(engine.manualSession == nil)
        #expect(harness.assertions.held.isEmpty)
    }

    @Test func shutdownReleasesEverythingAndStopsMonitors() throws {
        harness.processes.identities[Self.process.pid] = Self.process
        let engine = harness.startedEngine(config: NonSleepConfig(rules: [Self.processRule()]))
        try engine.manualOn(targets: [.display, .lidClosed], timer: .preset(.oneHour))

        engine.shutdown()

        #expect(harness.assertions.releaseAllCount == 1)
        #expect(harness.assertions.held.isEmpty)
        #expect(!harness.lid.isEnabled)
        #expect(!engine.isLidModeActive)
        #expect(!harness.apps.isStarted)
        #expect(!harness.power.isStarted)
        #expect(harness.apps.onChange == nil)
        #expect(harness.power.onChange == nil)
        #expect(harness.exits.cancelAllCount == 1)
        #expect(harness.exits.callbacks.isEmpty)
        #expect(harness.scheduler.scheduledAt == nil)
    }

    @Test func changesArePersistedToTheConfiguredPath() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("config.json").path
        let url = EngineDependencies.configURL(environment: [EngineDependencies.configPathVariable: path])
        #expect(url.path == path)
        let engine = harness.makeEngine(configStore: ConfigStore(url: url))
        engine.start()
        #expect(!FileManager.default.fileExists(atPath: path))

        let rule = Self.appRule("com.saved", [.display])
        engine.addRule(rule)
        engine.setBatteryFloor(percent: 35)

        let saved = try ConfigStore(url: url).load()
        #expect(saved.rules == [rule])
        #expect(saved.batteryFloorPercent == 35)
    }

    @Test func corruptedConfigIsKeptUntilTheUserChangesSomething() throws {
        let directory = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("config.json")
        let garbage = Data("{ not json".utf8)
        try garbage.write(to: url)
        let engine = harness.makeEngine(configStore: ConfigStore(url: url))

        engine.start()
        harness.apps.emit(["com.any"])

        guard case .configUnreadable = engine.lastError else {
            Issue.record("expected configUnreadable, got \(String(describing: engine.lastError))")
            return
        }
        #expect(engine.rules.isEmpty)
        #expect(try Data(contentsOf: url) == garbage)

        let rule = Self.appRule("com.saved", [.display])
        engine.addRule(rule)
        #expect(try ConfigStore(url: url).load().rules == [rule])
        let backups = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("config.unreadable-") }
        #expect(backups.count == 1)
        let backup = try #require(backups.first)
        #expect(try Data(contentsOf: directory.appendingPathComponent(backup)) == garbage)
    }
}
