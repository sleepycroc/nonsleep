import Foundation
import NonSleepCore

@MainActor
public protocol PowerAssertionApplying {
    func apply(_ targets: Set<KeepAwakeTarget>) throws
    func releaseAll()
}

/// Turns lid-closed sleep prevention on and off, together with its crash safety net.
@MainActor
public protocol LidControlling {
    func enable() throws
    func disable() throws
    /// Undoes a lid mode left behind by a previous run.
    func restoreIfNeeded() throws
    func isHelperInstalled() -> Bool
    func installHelper() async throws
}

@MainActor
public protocol AppMonitoring: AnyObject {
    var current: Set<String> { get }
    var onChange: ((Set<String>) -> Void)? { get set }
    func start()
    func stop()
}

@MainActor
public protocol ProcessExitWatching: AnyObject {
    func watch(pid: pid_t, onExit: @escaping @MainActor () -> Void)
    func cancel(pid: pid_t)
    func cancelAll()
}

@MainActor
public protocol ProcessIdentityLooking {
    func identity(of pid: pid_t) -> ProcessIdentity?
}

@MainActor
public protocol PowerMonitoring: AnyObject {
    var onChange: ((PowerSnapshot) -> Void)? { get set }
    func snapshot() -> PowerSnapshot
    func start()
    func stop()
}

@MainActor
public protocol EngineClock {
    var now: Date { get }
}

/// Runs one action at an exact time. Scheduling again replaces the pending action.
@MainActor
public protocol WakeScheduling: AnyObject {
    func schedule(at date: Date, _ action: @escaping @MainActor () -> Void)
    func cancel()
}

@MainActor
public protocol CompletionNotifying {
    func notifyProcessRuleCompleted(_ rule: Rule)
}

@MainActor
public protocol ConfigStoring {
    func load() throws -> NonSleepConfig
    func save(_ config: NonSleepConfig) throws
    func preserveUnreadableFile() throws
}

public struct EngineDependencies {
    public var assertions: any PowerAssertionApplying
    public var lid: any LidControlling
    public var apps: any AppMonitoring
    public var processExits: any ProcessExitWatching
    public var processes: any ProcessIdentityLooking
    public var power: any PowerMonitoring
    public var clock: any EngineClock
    public var scheduler: any WakeScheduling
    public var notifier: any CompletionNotifying
    public var configStore: any ConfigStoring
    public var calendar: Calendar

    public init(
        assertions: any PowerAssertionApplying,
        lid: any LidControlling,
        apps: any AppMonitoring,
        processExits: any ProcessExitWatching,
        processes: any ProcessIdentityLooking,
        power: any PowerMonitoring,
        clock: any EngineClock,
        scheduler: any WakeScheduling,
        notifier: any CompletionNotifying,
        configStore: any ConfigStoring,
        calendar: Calendar = .current
    ) {
        self.assertions = assertions
        self.lid = lid
        self.apps = apps
        self.processExits = processExits
        self.processes = processes
        self.power = power
        self.clock = clock
        self.scheduler = scheduler
        self.notifier = notifier
        self.configStore = configStore
        self.calendar = calendar
    }
}

public enum EngineError: Error, Hashable, Sendable {
    case configUnreadable(String)
    case configSaveFailed(String)
    case assertionFailed(String)
    case lidModeFailed(String)
    case lidHelperMissing
    case lidRestoreFailed(String)
    case helperInstallFailed(String)
}
