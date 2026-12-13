import Foundation
import NonSleepCore
import NonSleepSystem
import UserNotifications

extension PowerAssertionController: PowerAssertionApplying {}
extension RunningAppsMonitor: AppMonitoring {}
extension ProcessExitWatcher: ProcessExitWatching {}
extension ConfigStore: ConfigStoring {
    public func preserveUnreadableFile() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = url.deletingLastPathComponent().appendingPathComponent("config.unreadable-\(stamp).json")
        try FileManager.default.copyItem(at: url, to: backup)
    }
}

extension PowerStatusMonitor: PowerMonitoring {
    public func snapshot() -> PowerSnapshot { Self.current() }
}

public struct RunningProcessLookup: ProcessIdentityLooking {
    public init() {}

    public func identity(of pid: pid_t) -> ProcessIdentity? {
        RunningProcessList.identity(of: pid)
    }
}

public struct SystemClock: EngineClock {
    public init() {}

    public var now: Date { Date() }
}

@MainActor
public final class RunLoopWakeScheduler: WakeScheduling {
    private var timer: Timer?

    public init() {}

    public func schedule(at date: Date, _ action: @escaping @MainActor () -> Void) {
        cancel()
        let timer = Timer(fire: date, interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated { action() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public func cancel() {
        timer?.invalidate()
        timer = nil
    }
}

public struct UserNotificationNotifier: CompletionNotifying {
    public init() {}

    public func notifyProcessRuleCompleted(_ rule: Rule) {
        let body = "\(rule.name) finished, so its keep-awake rule was removed."
        // UNUserNotificationCenter traps outside an app bundle, which is how `swift run` launches us.
        guard Bundle.main.bundleIdentifier != nil else {
            NSLog("NonSleep: %@", body)
            return
        }
        let identifier = rule.id.uuidString
        Task {
            let content = UNMutableNotificationContent()
            content.title = "NonSleep"
            content.body = body
            let center = UNUserNotificationCenter.current()
            do {
                guard try await center.requestAuthorization(options: [.alert]) else {
                    NSLog("NonSleep: notifications not authorized: %@", body)
                    return
                }
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
            } catch {
                NSLog("NonSleep: completion notification failed: %@", String(describing: error))
            }
        }
    }
}

extension EngineDependencies {
    public static let configPathVariable = "NONSLEEP_CONFIG_PATH"

    static func configURL(environment: [String: String]) -> URL {
        guard let path = environment[configPathVariable], !path.isEmpty else { return ConfigStore.defaultURL }
        return URL(fileURLWithPath: path)
    }

    /// The real system adapters. `NONSLEEP_CONFIG_PATH` overrides the config location for QA and tests.
    @MainActor
    public static func live(environment: [String: String] = ProcessInfo.processInfo.environment) -> EngineDependencies {
        EngineDependencies(
            assertions: PowerAssertionController(),
            lid: LidModeController(steps: SystemLidSteps()),
            apps: RunningAppsMonitor(),
            processExits: ProcessExitWatcher(),
            processes: RunningProcessLookup(),
            power: PowerStatusMonitor(),
            clock: SystemClock(),
            scheduler: RunLoopWakeScheduler(),
            notifier: UserNotificationNotifier(),
            configStore: ConfigStore(url: configURL(environment: environment))
        )
    }
}
