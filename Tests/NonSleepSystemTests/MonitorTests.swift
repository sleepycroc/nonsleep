import Darwin
import Foundation
import NonSleepCore
import Testing
@testable import NonSleepSystem

/// Resolves exactly once, either from the awaited event or from the timeout.
private final class OneShot: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, Never>?
    private var result: Bool?

    func resolve(_ value: Bool) {
        lock.lock()
        guard result == nil else { lock.unlock(); return }
        result = value
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: value)
    }

    /// Returns true if resolved by the event, false if the timeout won.
    func wait(timeout: Duration) async -> Bool {
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            self?.resolve(false)
        }
        defer { timer.cancel() }
        return await withCheckedContinuation { continuation in
            lock.lock()
            if let result {
                lock.unlock()
                continuation.resume(returning: result)
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }
    }
}

private func spawn(_ path: String, _ arguments: [String] = []) throws -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    try process.run()
    return process
}

@MainActor
@Suite struct MonitorProcessExitTests {
    @Test func notifiesWhenWatchedChildExits() async throws {
        let child = try spawn("/bin/sleep", ["30"])
        defer {
            if child.isRunning { child.terminate() }
            child.waitUntilExit()
        }
        let watcher = ProcessExitWatcher()
        defer { watcher.cancelAll() }
        let exited = OneShot()

        watcher.watch(pid: child.processIdentifier) { exited.resolve(true) }
        #expect(watcher.watchedPIDs == [child.processIdentifier])
        child.terminate()

        #expect(await exited.wait(timeout: .seconds(10)))
        #expect(watcher.watchedPIDs.isEmpty)
    }

    @Test func alreadyDeadPidNotifiesImmediately() throws {
        let child = try spawn("/usr/bin/true")
        child.waitUntilExit()
        let watcher = ProcessExitWatcher()
        var notifications = 0

        watcher.watch(pid: child.processIdentifier) { notifications += 1 }

        #expect(notifications == 1)
        #expect(watcher.watchedPIDs.isEmpty)
    }

    @Test func cancelStopsWatching() throws {
        let first = try spawn("/bin/sleep", ["30"])
        let second = try spawn("/bin/sleep", ["30"])
        defer {
            for child in [first, second] {
                child.terminate()
                child.waitUntilExit()
            }
        }
        let watcher = ProcessExitWatcher()
        watcher.watch(pid: first.processIdentifier) {}
        watcher.watch(pid: second.processIdentifier) {}

        watcher.cancel(pid: first.processIdentifier)
        #expect(watcher.watchedPIDs == [second.processIdentifier])
        watcher.cancelAll()
        #expect(watcher.watchedPIDs.isEmpty)
    }
}

@Suite struct MonitorProcessListTests {
    @Test func listContainsOwnProcessWithMatchingStartTime() throws {
        let pid = getpid()
        let identity = try #require(RunningProcessList.identity(of: pid))
        let entry = try #require(RunningProcessList.current().first { $0.identity.pid == pid })

        #expect(entry.identity == identity)
        #expect(!entry.name.isEmpty)
        #expect(identity.startTime <= Date())
    }

    @Test func identityOfMissingPidIsNil() throws {
        let child = try spawn("/usr/bin/true")
        child.waitUntilExit()
        #expect(RunningProcessList.identity(of: child.processIdentifier) == nil)
    }

    @Test func samePidWithDifferentStartTimeIsDifferentIdentity() throws {
        let identity = try #require(RunningProcessList.identity(of: getpid()))
        let reused = ProcessIdentity(pid: identity.pid, startTime: identity.startTime.addingTimeInterval(0.000_001))
        #expect(reused != identity)
    }
}

@MainActor
@Suite struct MonitorSystemStateTests {
    @Test func powerSnapshotIsPlausible() {
        let snapshot = PowerStatusMonitor.current()
        if let percent = snapshot.batteryPercent {
            #expect((0...100).contains(percent))
        }
        #expect(ThermalLevel.allCases.contains(snapshot.thermal))

        let monitor = PowerStatusMonitor()
        monitor.start()
        monitor.stop()
    }

    @Test func runningAppsQuerySucceeds() {
        let monitor = RunningAppsMonitor()
        #expect(monitor.current.allSatisfy { !$0.isEmpty })
        monitor.start()
        monitor.stop()
    }
}
