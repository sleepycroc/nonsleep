import Foundation

public struct LidRestoreJournal: Sendable {
    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NonSleep", isDirectory: true)
    }

    public let markerURL: URL
    let controller: LidSleepController
    let watchdog: LidWatchdog
    let agent: LidRestoreAgent

    public init(
        directory: URL = LidRestoreJournal.defaultDirectory,
        controller: LidSleepController,
        watchdog: LidWatchdog,
        agent: LidRestoreAgent
    ) {
        self.markerURL = directory.appendingPathComponent("lid-mode-active")
        self.controller = controller
        self.watchdog = watchdog
        self.agent = agent
    }

    public var isRecorded: Bool {
        FileManager.default.fileExists(atPath: markerURL.path)
    }

    public func record() throws {
        try FileManager.default.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(ISO8601DateFormatter().string(from: Date()).utf8).write(to: markerURL, options: .atomic)
    }

    public func clear() throws {
        do {
            try FileManager.default.removeItem(at: markerURL)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }

    /// Call at app launch. Returns whether lid-closed sleep had to be re-enabled.
    /// On failure the marker, watchdog, and agent stay in place so a later attempt or login can still restore.
    @discardableResult
    public func restoreIfNeeded() throws -> Bool {
        var restored = false
        if isRecorded, try controller.isSleepDisabled() {
            try controller.setSleepDisabled(false)
            restored = true
        }
        watchdog.stop()
        try agent.remove()
        try clear()
        return restored
    }
}
