import Darwin
import Dispatch

/// Notifies once when a watched process exits.
@MainActor
public final class ProcessExitWatcher {
    private struct Watch {
        let source: any DispatchSourceProcess
        let onExit: @MainActor () -> Void
    }

    private var watches: [pid_t: Watch] = [:]

    public init() {}

    /// PIDs currently being watched.
    public var watchedPIDs: Set<pid_t> { Set(watches.keys) }

    /// Calls `onExit` once when `pid` exits. A pid that is already gone is reported synchronously.
    /// Watching a pid again replaces its previous watch.
    public func watch(pid: pid_t, onExit: @escaping @MainActor () -> Void) {
        cancel(pid: pid)
        guard Self.isAlive(pid) else {
            onExit()
            return
        }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.fire(pid) }
        }
        watches[pid] = Watch(source: source, onExit: onExit)
        source.resume()
        // The process may have exited between the liveness check and the source registration.
        if !Self.isAlive(pid) {
            fire(pid)
        }
    }

    public func cancel(pid: pid_t) {
        watches.removeValue(forKey: pid)?.source.cancel()
    }

    public func cancelAll() {
        watches.values.forEach { $0.source.cancel() }
        watches = [:]
    }

    private func fire(_ pid: pid_t) {
        guard let watch = watches.removeValue(forKey: pid) else { return }
        watch.source.cancel()
        watch.onExit()
    }

    /// EPERM means the process exists but belongs to someone else, so only ESRCH counts as gone.
    private nonisolated static func isAlive(_ pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        return kill(pid, 0) == 0 || errno != ESRCH
    }
}
