import Darwin
import Foundation
import NonSleepCore

/// Lists the current user's processes, identified by pid plus start time so a reused pid is not mistaken for the original.
public enum RunningProcessList {
    public struct Entry: Hashable, Sendable {
        public var identity: ProcessIdentity
        public var name: String

        public init(identity: ProcessIdentity, name: String) {
            self.identity = identity
            self.name = name
        }
    }

    /// Live (non-zombie) processes owned by the current user.
    public static func current() -> [Entry] {
        fetch([CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())])
            .filter { $0.kp_proc.p_stat != SZOMB }
            .map { info in Entry(identity: identity(from: info), name: name(from: info)) }
    }

    /// Identity of the process with `pid`, or nil if no such process exists.
    public static func identity(of pid: pid_t) -> ProcessIdentity? {
        fetch([CTL_KERN, KERN_PROC, KERN_PROC_PID, pid])
            .first { $0.kp_proc.p_pid == pid }
            .map(identity(from:))
    }

    private static func fetch(_ mib: [Int32]) -> [kinfo_proc] {
        var mib = mib
        let stride = MemoryLayout<kinfo_proc>.stride
        while true {
            var size = 0
            guard sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0 else { return [] }
            if size == 0 { return [] }
            // Leave headroom for processes spawned between the two calls.
            var buffer = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 16)
            size = buffer.count * stride
            if sysctl(&mib, u_int(mib.count), &buffer, &size, nil, 0) == 0 {
                return Array(buffer.prefix(size / stride))
            }
            if errno != ENOMEM { return [] }
        }
    }

    private static func identity(from info: kinfo_proc) -> ProcessIdentity {
        let start = info.kp_proc.p_starttime
        return ProcessIdentity(
            pid: info.kp_proc.p_pid,
            startTime: Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
        )
    }

    /// Prefers proc_name (up to 2*MAXCOMLEN) over the 16-byte p_comm.
    private static func name(from info: kinfo_proc) -> String {
        var buffer = [UInt8](repeating: 0, count: Int(2 * MAXCOMLEN) + 1)
        if proc_name(info.kp_proc.p_pid, &buffer, UInt32(buffer.count)) > 0 {
            return decodeCString(buffer)
        }
        var comm = info.kp_proc.p_comm
        return withUnsafeBytes(of: &comm) { decodeCString($0) }
    }

    private static func decodeCString<Bytes: Collection<UInt8>>(_ bytes: Bytes) -> String {
        String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}
