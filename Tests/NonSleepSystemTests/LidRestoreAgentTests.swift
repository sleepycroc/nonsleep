import Foundation
import Testing
@testable import NonSleepSystem

@Suite struct LidRestoreAgentTests {
    @Test func installsALintCleanRunAtLoadPlistAndRemovesIt() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let agent = LidRestoreAgent(directory: directory.appendingPathComponent("LaunchAgents"))

        try agent.install()

        #expect(agent.plistURL.lastPathComponent == "com.sleepycroc.nonsleep.lid-restore.plist")
        let lint = try ProcessCommandRunner().run("/usr/bin/plutil", ["-lint", agent.plistURL.path])
        #expect(lint.status == 0, "\(lint.stdout)\(lint.stderr)")
        let plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: agent.plistURL), format: nil)
                as? [String: Any]
        )
        #expect(Set(plist.keys) == ["Label", "ProgramArguments", "RunAtLoad"])
        #expect(plist["Label"] as? String == "com.sleepycroc.nonsleep.lid-restore")
        #expect(plist["RunAtLoad"] as? Bool == true)
        #expect(plist["ProgramArguments"] as? [String] == [
            "/usr/bin/sudo", "-n", "/usr/bin/pmset", "-a", "disablesleep", "0",
        ])

        try agent.remove()
        #expect(!agent.isInstalled)
        try agent.remove()
    }
}
