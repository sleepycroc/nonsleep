import Combine
import Foundation
import NonSleepCore

@MainActor
public final class AppEngine: ObservableObject {
    @Published public private(set) var targets: Set<KeepAwakeTarget> = []
    @Published public private(set) var sources: [KeepAwakeTarget: Set<TargetSource>] = [:]
    @Published public private(set) var blockedReason: SafetyReason?
    @Published public private(set) var activeRuleIDs: Set<UUID> = []
    @Published public private(set) var isAutoPaused = false
    @Published public private(set) var manualSession: ManualSession?
    @Published public private(set) var rules: [Rule] = []
    @Published public private(set) var batteryFloorPercent: Int
    @Published public private(set) var manualDefaultTargets: Set<KeepAwakeTarget>
    @Published public private(set) var isHelperInstalled = false
    @Published public private(set) var isLidModeActive = false
    @Published public private(set) var lastError: EngineError?

    private let deps: EngineDependencies
    private var config = NonSleepConfig()
    private var persistedConfig: NonSleepConfig?
    /// Set when the stored config could not be read, so the unreadable file survives until the user changes something.
    private var persistenceSuspended = false
    private var runningBundleIDs: Set<String> = []
    private var power = PowerSnapshot(isOnBattery: false, batteryPercent: nil, thermal: .nominal)
    private var watchedPIDs: Set<pid_t> = []
    private var isRunning = false

    public init(dependencies: EngineDependencies) {
        deps = dependencies
        batteryFloorPercent = config.batteryFloorPercent
        manualDefaultTargets = config.manualDefaultTargets
    }

    // MARK: Lifecycle

    public func start() {
        guard !isRunning else { return }
        loadConfig()
        do {
            try deps.lid.restoreIfNeeded()
        } catch {
            lastError = .lidRestoreFailed(String(describing: error))
        }
        isHelperInstalled = deps.lid.isHelperInstalled()
        dropStaleProcessRules()

        deps.apps.onChange = { [weak self] bundleIDs in
            self?.runningBundleIDs = bundleIDs
            self?.recompute()
        }
        deps.power.onChange = { [weak self] snapshot in
            self?.power = snapshot
            self?.recompute()
        }
        deps.apps.start()
        deps.power.start()
        runningBundleIDs = deps.apps.current
        power = deps.power.snapshot()

        isRunning = true
        syncProcessWatches()
        recompute()
    }

    public func shutdown() {
        guard isRunning else { return }
        isRunning = false
        deps.scheduler.cancel()
        deps.apps.onChange = nil
        deps.power.onChange = nil
        deps.apps.stop()
        deps.power.stop()
        deps.processExits.cancelAll()
        watchedPIDs = []
        deps.assertions.releaseAll()
        if isLidModeActive {
            setLidMode(false)
        }
    }

    /// Re-evaluates against the current time. The scheduled wake cannot see a system sleep or a clock
    /// change, so the app calls this when either one ends.
    public func refresh() {
        recompute()
    }

    // MARK: Manual session

    public func manualOn(targets: Set<KeepAwakeTarget>? = nil, timer: ManualTimer? = nil) throws {
        let endsAt = try timer.map { try $0.endsAt(from: deps.clock.now, calendar: deps.calendar) }
        config.manual = ManualSession(targets: targets ?? config.manualDefaultTargets, endsAt: endsAt)
        userChanged()
    }

    /// Ends the manual session and pauses the rules active right now until the active set changes.
    public func manualOff() {
        config.manual = nil
        config.autoPause = KeepAwakeResolver.pauseAfterManualOff(activeRuleIDs: currentActiveRuleIDs(at: deps.clock.now))
        userChanged()
    }

    public func setManualTargets(_ targets: Set<KeepAwakeTarget>) {
        guard config.manual != nil else { return }
        config.manual?.targets = targets
        userChanged()
    }

    /// Replaces the running session's end time; `nil` keeps it on until turned off.
    public func setTimer(_ timer: ManualTimer?) throws {
        guard config.manual != nil else { return }
        let endsAt = try timer.map { try $0.endsAt(from: deps.clock.now, calendar: deps.calendar) }
        config.manual?.endsAt = endsAt
        userChanged()
    }

    // MARK: Rules and settings

    public func addRule(_ rule: Rule) {
        config.rules.append(rule)
        userChanged()
    }

    public func updateRule(_ rule: Rule) {
        guard let index = config.rules.firstIndex(where: { $0.id == rule.id }) else { return }
        config.rules[index] = rule
        userChanged()
    }

    public func deleteRule(id: UUID) {
        config.rules.removeAll { $0.id == id }
        userChanged()
    }

    public func toggleRule(id: UUID) {
        guard let index = config.rules.firstIndex(where: { $0.id == id }) else { return }
        config.rules[index].isEnabled.toggle()
        userChanged()
    }

    public func setBatteryFloor(percent: Int) {
        config.batteryFloorPercent = percent
        userChanged()
    }

    public func setManualDefaultTargets(_ targets: Set<KeepAwakeTarget>) {
        config.manualDefaultTargets = targets
        userChanged()
    }

    public func installLidHelper() async {
        do {
            try await deps.lid.installHelper()
        } catch {
            lastError = .helperInstallFailed(String(describing: error))
        }
        isHelperInstalled = deps.lid.isHelperInstalled()
        recompute()
    }

    public func dismissError() {
        lastError = nil
    }

    // MARK: Pipeline

    private func userChanged() {
        if persistenceSuspended {
            do {
                try deps.configStore.preserveUnreadableFile()
                persistenceSuspended = false
            } catch {
                lastError = .configSaveFailed("could not back up the unreadable config: \(error)")
            }
        }
        syncProcessWatches()
        recompute()
    }

    private func recompute() {
        guard isRunning else {
            publishConfig()
            return
        }
        let now = deps.clock.now
        if config.manual?.isExpired(at: now) == true {
            config.manual = nil
        }

        let active = currentActiveRuleIDs(at: now)
        // resolve() treats any pause as paused, so a pause outlived by an active-set change must go first.
        if let pause = config.autoPause {
            config.autoPause = KeepAwakeResolver.updatedPause(pause, activeRuleIDs: active)
        }
        let resolution = KeepAwakeResolver.resolve(
            rules: config.rules,
            activeRuleIDs: active,
            manual: config.manual,
            pause: config.autoPause,
            now: now
        )
        let verdict = SafetyPolicy.evaluate(
            targets: resolution.targets,
            power: power,
            batteryFloorPercent: config.batteryFloorPercent
        )

        do {
            try deps.assertions.apply(verdict.allowed.subtracting([.lidClosed]))
        } catch {
            lastError = .assertionFailed(String(describing: error))
        }
        let wantsLid = verdict.allowed.contains(.lidClosed)
        if wantsLid != isLidModeActive {
            setLidMode(wantsLid)
        }
        persistIfChanged()

        activeRuleIDs = active
        targets = verdict.allowed
        sources = resolution.sources.filter { verdict.allowed.contains($0.key) }
        blockedReason = verdict.blockedReason
        publishConfig()
        scheduleNextWake(after: now)
    }

    private func currentActiveRuleIDs(at now: Date) -> Set<UUID> {
        let liveProcesses = Set(config.rules.compactMap { rule -> ProcessIdentity? in
            guard case let .processRunning(process, _) = rule.condition,
                  deps.processes.identity(of: process.pid) == process
            else { return nil }
            return process
        })
        let context = ConditionContext(now: now, runningBundleIDs: runningBundleIDs, liveProcesses: liveProcesses)
        return RuleMatcher.activeRuleIDs(rules: config.rules, context: context, calendar: deps.calendar)
    }

    private func setLidMode(_ enabled: Bool) {
        do {
            if enabled {
                guard isHelperInstalled else {
                    lastError = .lidHelperMissing
                    return
                }
                try deps.lid.enable()
            } else {
                try deps.lid.disable()
            }
            isLidModeActive = enabled
        } catch {
            lastError = .lidModeFailed(String(describing: error))
        }
    }

    private func scheduleNextWake(after now: Date) {
        var wakeTimes = config.manual?.endsAt.map { [$0] } ?? []
        for rule in config.rules where rule.isEnabled {
            if case let .schedule(schedule) = rule.condition,
               let transition = schedule.nextTransition(after: now, calendar: deps.calendar) {
                wakeTimes.append(transition)
            }
        }
        guard let next = wakeTimes.min() else {
            deps.scheduler.cancel()
            return
        }
        deps.scheduler.schedule(at: next) { [weak self] in self?.recompute() }
    }

    private func publishConfig() {
        manualSession = config.manual
        isAutoPaused = config.autoPause != nil
        rules = config.rules
        batteryFloorPercent = config.batteryFloorPercent
        manualDefaultTargets = config.manualDefaultTargets
    }

    // MARK: Persistence

    private func loadConfig() {
        do {
            config = try deps.configStore.load()
            persistedConfig = config
        } catch {
            config = NonSleepConfig()
            persistenceSuspended = true
            lastError = .configUnreadable(String(describing: error))
        }
    }

    private func persistIfChanged() {
        guard !persistenceSuspended, config != persistedConfig else { return }
        do {
            try deps.configStore.save(config)
            persistedConfig = config
        } catch {
            lastError = .configSaveFailed(String(describing: error))
        }
    }

    // MARK: Process rules

    /// A stored pid that now belongs to another process, or to none, means the original run already ended.
    private func dropStaleProcessRules() {
        config.rules.removeAll { rule in
            guard case let .processRunning(process, _) = rule.condition else { return false }
            return deps.processes.identity(of: process.pid) != process
        }
    }

    private func syncProcessWatches() {
        guard isRunning else { return }
        let wanted = Set(config.rules.compactMap { rule -> pid_t? in
            guard case let .processRunning(process, _) = rule.condition else { return nil }
            return process.pid
        })
        for pid in watchedPIDs.subtracting(wanted) {
            deps.processExits.cancel(pid: pid)
            watchedPIDs.remove(pid)
        }
        for pid in wanted.subtracting(watchedPIDs) {
            watchedPIDs.insert(pid)
            deps.processExits.watch(pid: pid) { [weak self] in self?.processExited(pid) }
        }
    }

    private func processExited(_ pid: pid_t) {
        watchedPIDs.remove(pid)
        let finished = config.rules.filter { rule in
            guard case let .processRunning(process, _) = rule.condition else { return false }
            return process.pid == pid
        }
        guard !finished.isEmpty else { return }
        let finishedIDs = Set(finished.map(\.id))
        config.rules.removeAll { finishedIDs.contains($0.id) }
        finished.forEach(deps.notifier.notifyProcessRuleCompleted)
        recompute()
    }
}
