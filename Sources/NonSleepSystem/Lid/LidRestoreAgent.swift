import Foundation

/// A LaunchAgent that restores lid-closed sleep at the next login, covering reboots and power loss.
/// Only the plist is written: loading it with launchctl would run it at once and end lid mode.
public struct LidRestoreAgent: Sendable {
    public static let label = "com.sleepycroc.nonsleep.lid-restore"

    public static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    public let plistURL: URL

    public init(directory: URL = LidRestoreAgent.defaultDirectory) {
        self.plistURL = directory.appendingPathComponent("\(Self.label).plist")
    }

    public var isInstalled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    public func install() throws {
        let plist: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": ["/usr/bin/sudo", "-n"] + SudoersRule.command(disabled: false),
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: plistURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: plistURL, options: .atomic)
    }

    public func remove() throws {
        do {
            try FileManager.default.removeItem(at: plistURL)
        } catch CocoaError.fileNoSuchFile {
            return
        }
    }
}
