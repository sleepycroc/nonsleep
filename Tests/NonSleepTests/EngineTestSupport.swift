import Foundation
import NonSleepCore
@testable import NonSleep

@MainActor
final class EventLog {
    var events: [String] = []
}

struct FakeFailure: Error, Equatable {}

@MainActor
final class FakeAssertions: PowerAssertionApplying {
    let log: EventLog
    private(set) var held: Set<KeepAwakeTarget> = []
    private(set) var releaseAllCount = 0

    init(log: EventLog) { self.log = log }

    func apply(_ targets: Set<KeepAwakeTarget>) throws {
        log.events.append("assertions.apply")
        held = targets
    }

    func releaseAll() {
        log.events.append("assertions.releaseAll")
        held = []
        releaseAllCount += 1
    }
}

@MainActor
final class FakeLid: LidControlling {
    let log: EventLog
    var helperInstalled = true
    var enableError: (any Error)?
    private(set) var isEnabled = false

    init(log: EventLog) { self.log = log }

    func enable() throws {
        log.events.append("lid.enable")
        if let enableError { throw enableError }
        isEnabled = true
    }

    func disable() throws {
        log.events.append("lid.disable")
        isEnabled = false
    }

    func restoreIfNeeded() throws { log.events.append("lid.restore") }
    func isHelperInstalled() -> Bool { helperInstalled }
    func installHelper() async throws { helperInstalled = true }
}

@MainActor
final class FakeApps: AppMonitoring {
    var current: Set<String> = []
    var onChange: ((Set<String>) -> Void)?
    private(set) var isStarted = false

    func start() { isStarted = true }
    func stop() { isStarted = false }

    func emit(_ bundleIDs: Set<String>) {
        current = bundleIDs
        onChange?(bundleIDs)
    }
}

@MainActor
final class FakePower: PowerMonitoring {
    var current = PowerSnapshot(isOnBattery: false, batteryPercent: 100, thermal: .nominal)
    var onChange: ((PowerSnapshot) -> Void)?
    private(set) var isStarted = false

    func snapshot() -> PowerSnapshot { current }
    func start() { isStarted = true }
    func stop() { isStarted = false }

    func emit(_ snapshot: PowerSnapshot) {
        current = snapshot
        onChange?(snapshot)
    }
}

@MainActor
final class FakeExitWatcher: ProcessExitWatching {
    private(set) var callbacks: [pid_t: @MainActor () -> Void] = [:]
    private(set) var cancelAllCount = 0

    func watch(pid: pid_t, onExit: @escaping @MainActor () -> Void) { callbacks[pid] = onExit }
    func cancel(pid: pid_t) { callbacks[pid] = nil }

    func cancelAll() {
        callbacks = [:]
        cancelAllCount += 1
    }

    /// Returns the callback so a test can replay a duplicate delivery.
    @discardableResult
    func exit(_ pid: pid_t) -> (@MainActor () -> Void)? {
        let callback = callbacks.removeValue(forKey: pid)
        callback?()
        return callback
    }
}

@MainActor
final class FakeProcesses: ProcessIdentityLooking {
    var identities: [pid_t: ProcessIdentity] = [:]

    func identity(of pid: pid_t) -> ProcessIdentity? { identities[pid] }
}

@MainActor
final class FakeClock: EngineClock {
    var now: Date

    init(now: Date) { self.now = now }
}

@MainActor
final class FakeScheduler: WakeScheduling {
    private(set) var scheduledAt: Date?
    private var action: (@MainActor () -> Void)?
    private(set) var cancelCount = 0

    func schedule(at date: Date, _ action: @escaping @MainActor () -> Void) {
        scheduledAt = date
        self.action = action
    }

    func cancel() {
        scheduledAt = nil
        action = nil
        cancelCount += 1
    }

    func fire() {
        let pending = action
        scheduledAt = nil
        action = nil
        pending?()
    }
}

@MainActor
final class FakeNotifier: CompletionNotifying {
    private(set) var completed: [Rule] = []

    func notifyProcessRuleCompleted(_ rule: Rule) { completed.append(rule) }
}

@MainActor
final class MemoryConfigStore: ConfigStoring {
    var stored: NonSleepConfig?
    private(set) var saveCount = 0

    func load() throws -> NonSleepConfig { stored ?? NonSleepConfig() }

    func save(_ config: NonSleepConfig) throws {
        stored = config
        saveCount += 1
    }

    func preserveUnreadableFile() throws {}
}

@MainActor
final class EngineHarness {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// Monday 2026-12-14 08:00 UTC.
    static let start = Date(timeIntervalSince1970: 1_797_235_200)

    let log = EventLog()
    lazy var assertions = FakeAssertions(log: log)
    lazy var lid = FakeLid(log: log)
    let apps = FakeApps()
    let power = FakePower()
    let exits = FakeExitWatcher()
    let processes = FakeProcesses()
    let clock = FakeClock(now: EngineHarness.start)
    let scheduler = FakeScheduler()
    let notifier = FakeNotifier()
    let store = MemoryConfigStore()

    func makeEngine(configStore: (any ConfigStoring)? = nil) -> AppEngine {
        AppEngine(dependencies: EngineDependencies(
            assertions: assertions,
            lid: lid,
            apps: apps,
            processExits: exits,
            processes: processes,
            power: power,
            clock: clock,
            scheduler: scheduler,
            notifier: notifier,
            configStore: configStore ?? store,
            calendar: Self.calendar
        ))
    }

    func startedEngine(config: NonSleepConfig? = nil) -> AppEngine {
        store.stored = config
        let engine = makeEngine()
        engine.start()
        return engine
    }
}
