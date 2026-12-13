import Darwin
import Foundation

public enum LidWatchdogError: Error, Equatable {
    case spawnFailed(errno: Int32)
}

/// A detached `/bin/sh` that waits for the app to exit by any means, SIGKILL included,
/// and then runs `restoreCommand`. It leads its own session, so signals aimed at the app's
/// process group or a closed terminal do not reach it.
public struct LidWatchdog: Sendable {
    public static let defaultRestoreCommand =
        "/usr/bin/sudo -n " + SudoersRule.command(disabled: false).joined(separator: " ")

    public let recordURL: URL
    let restoreCommand: String

    public init(stateDirectory: URL, restoreCommand: String = LidWatchdog.defaultRestoreCommand) {
        self.recordURL = stateDirectory.appendingPathComponent("lid-watchdog")
        self.restoreCommand = restoreCommand
    }

    @discardableResult
    public func start(watching appPID: pid_t = getpid()) throws -> pid_t {
        stop()
        let script = "/usr/bin/caffeinate -w \(appPID); \(restoreCommand)"
        let pid = try Self.spawnDetached(["/bin/sh", "-c", script])
        // A missing record would leave the watchdog unstoppable, so take it down rather than leak it.
        do {
            try FileManager.default.createDirectory(
                at: recordURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let record = "\(pid) \(Self.startTime(of: pid) ?? 0)\n"
            try Data(record.utf8).write(to: recordURL, options: .atomic)
        } catch {
            Self.terminate(pid)
            throw error
        }
        return pid
    }

    public func stop() {
        guard let (pid, startTime) = readRecord() else { return }
        if Self.startTime(of: pid) == startTime {
            Self.terminate(pid)
        } else {
            _ = waitpid(pid, nil, WNOHANG)
        }
        try? FileManager.default.removeItem(at: recordURL)
    }

    public func runningPID() -> pid_t? {
        guard let (pid, startTime) = readRecord(), Self.startTime(of: pid) == startTime else { return nil }
        return pid
    }

    private func readRecord() -> (pid_t, UInt64)? {
        guard let text = try? String(contentsOf: recordURL, encoding: .utf8) else { return nil }
        let fields = text.split(whereSeparator: \.isWhitespace)
        guard fields.count == 2, let pid = pid_t(fields[0]), pid > 1, let start = UInt64(fields[1]) else {
            return nil
        }
        return (pid, start)
    }

    // The start time guards against killing an unrelated process that reused a recorded PID.
    static func startTime(of pid: pid_t) -> UInt64? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
    }

    private static func terminate(_ pid: pid_t) {
        kill(-pid, SIGKILL)
        _ = waitpid(pid, nil, 0)
    }

    private static func spawnDetached(_ argv: [String]) throws -> pid_t {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        let flags = POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF
            | POSIX_SPAWN_SETSIGMASK
        posix_spawnattr_setflags(&attributes, Int16(flags))
        var allSignals = ~sigset_t(0)
        posix_spawnattr_setsigdefault(&attributes, &allSignals)
        var noSignals = sigset_t(0)
        posix_spawnattr_setsigmask(&attributes, &noSignals)

        var fileActions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fileActions)
        defer { posix_spawn_file_actions_destroy(&fileActions) }
        posix_spawn_file_actions_addopen(&fileActions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&fileActions, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&fileActions, 2, "/dev/null", O_WRONLY, 0)

        let cArguments: [UnsafeMutablePointer<CChar>?] = argv.map { strdup($0) } + [nil]
        let cEnvironment: [UnsafeMutablePointer<CChar>?] = [strdup("PATH=/usr/bin:/bin:/usr/sbin:/sbin"), nil]
        defer { (cArguments + cEnvironment).forEach { free($0) } }

        var pid: pid_t = 0
        let status = posix_spawn(&pid, argv[0], &fileActions, &attributes, cArguments, cEnvironment)
        guard status == 0 else { throw LidWatchdogError.spawnFailed(errno: status) }
        return pid
    }
}
