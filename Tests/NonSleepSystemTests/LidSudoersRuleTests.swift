import Foundation
import Testing
@testable import NonSleepSystem

@Suite struct LidSudoersRuleTests {
    @Test func ruleAllowsExactlyTheTwoPmsetCommands() throws {
        let text = try SudoersRule.text(user: "alice")
        let rules = text.split(separator: "\n").filter { !$0.hasPrefix("#") }
        #expect(rules == [
            "alice ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1",
        ])
    }

    @Test(arguments: ["alice", "first.last", "build-bot_2", NSUserName()])
    func generatedRulePassesVisudo(user: String) throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("nonsleep")
        try Data(SudoersRule.text(user: user).utf8).write(to: file)

        let result = try ProcessCommandRunner().run("/usr/sbin/visudo", ["-cf", file.path])

        #expect(result.status == 0, "\(result.stdout)\(result.stderr)")
    }

    @Test(arguments: ["", "ALL", "alice bob", "root,alice", "alice\nALL ALL=(ALL) ALL", "%admin", "al'ice", "ålice", "a:b"])
    func rejectsUsernamesOutsideTheAllowedCharacters(user: String) {
        #expect(throws: SudoersRuleError.invalidUsername(user)) {
            try SudoersRule.text(user: user)
        }
    }
}
