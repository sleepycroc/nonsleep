import AppKit
import UserNotifications

/// Ties the engine to the life of the process: starts it at launch, makes every way out release what it
/// holds, and re-evaluates after time jumps that its scheduled wake cannot see.
@MainActor
final class AppLifecycle {
    private let engine: AppEngine
    private var signalSources: [any DispatchSourceSignal] = []
    private var observers: [any NSObjectProtocol] = []

    init(engine: AppEngine) {
        self.engine = engine
    }

    func start() {
        // The ways out are wired first, so a signal that lands during start-up still shuts down cleanly.
        installSignalHandlers()
        observeTermination()
        engine.start()
        observeTimeJumps()
        requestNotificationAuthorization()
    }

    /// Left alone, SIGTERM and SIGINT kill the process without `shutdown()`, which would strand lid mode.
    private func installSignalHandlers() {
        signalSources = [SIGTERM, SIGINT].map { number -> any DispatchSourceSignal in
            // The default action has to be off, or the process dies before the source hears of the signal.
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { [engine] in
                MainActor.assumeIsolated {
                    engine.shutdown()
                    NSApplication.shared.terminate(nil)
                }
            }
            source.resume()
            return source
        }
    }

    private func observeTermination() {
        // No queue: the block runs inside the post, so the engine has let go before the process exits.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: nil
        ) { [engine] _ in
            MainActor.assumeIsolated { engine.shutdown() }
        })
    }

    /// Sleep and clock changes move wall time without firing the engine's scheduled wake.
    private func observeTimeJumps() {
        let refresh: @Sendable (Notification) -> Void = { [engine] _ in
            MainActor.assumeIsolated { engine.refresh() }
        }
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh
        ))
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSSystemClockDidChange, object: nil, queue: .main, using: refresh
        ))
    }

    private func requestNotificationAuthorization() {
        // UNUserNotificationCenter traps outside an app bundle, which is how `swift run` launches us.
        guard Bundle.main.bundleIdentifier != nil else { return }
        Task {
            do {
                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
            } catch {
                NSLog("NonSleep: notification authorization failed: %@", String(describing: error))
            }
        }
    }
}
