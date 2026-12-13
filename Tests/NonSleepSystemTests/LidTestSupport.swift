import Foundation
@testable import NonSleepSystem

final class FakeCommandRunner: CommandRunner, @unchecked Sendable {
    struct Call: Equatable {
        var executable: String
        var arguments: [String]
    }

    private let lock = NSLock()
    private var recorded: [Call] = []
    private let respond: @Sendable (Call) -> CommandResult

    init(respond: @escaping @Sendable (Call) -> CommandResult) {
        self.respond = respond
    }

    var calls: [Call] {
        lock.withLock { recorded }
    }

    func run(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        let call = Call(executable: executable, arguments: arguments)
        lock.withLock { recorded.append(call) }
        return respond(call)
    }
}

func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("NonSleepLidTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private final class ResumeOnce: @unchecked Sendable {
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Bool) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}

/// Subscribes to directory changes first, then checks, so a write between the two is never missed.
func waitForFile(_ url: URL, timeout: TimeInterval) async -> Bool {
    let descriptor = open(url.deletingLastPathComponent().path, O_EVTONLY)
    guard descriptor >= 0 else { return false }
    let queue = DispatchQueue(label: "NonSleepLidTests.waitForFile")
    let source = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: descriptor,
        eventMask: [.write, .link, .rename, .extend],
        queue: queue
    )
    source.setCancelHandler { close(descriptor) }
    let exists: @Sendable () -> Bool = { FileManager.default.fileExists(atPath: url.path) }

    let found = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
        let once = ResumeOnce(continuation)
        source.setEventHandler { if exists() { once.resume(true) } }
        source.resume()
        queue.async { if exists() { once.resume(true) } }
        queue.asyncAfter(deadline: .now() + timeout) { once.resume(exists()) }
    }
    source.cancel()
    return found
}

func isAlive(_ pid: pid_t) -> Bool {
    kill(pid, 0) == 0
}
