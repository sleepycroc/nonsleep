import Foundation

public enum LidSleepError: Error, Equatable {
    case commandFailed(command: String, status: Int32, stderr: String)
    case invalidSudoersRule(String)
    case sleepDisabledStateUnavailable
    case helperNotInstalled
}

public struct LidSleepController: Sendable {
    static let sudoPath = "/usr/bin/sudo"
    static let visudoPath = "/usr/sbin/visudo"
    static let osascriptPath = "/usr/bin/osascript"

    let runner: any CommandRunner
    let user: String
    let stagingDirectory: URL

    public init(
        runner: any CommandRunner = ProcessCommandRunner(),
        user: String = NSUserName(),
        stagingDirectory: URL = FileManager.default.temporaryDirectory
    ) {
        self.runner = runner
        self.user = user
        self.stagingDirectory = stagingDirectory
    }

    public func isHelperInstalled() -> Bool {
        let arguments = ["-n", "-l"] + SudoersRule.command(disabled: true)
        return (try? runner.run(Self.sudoPath, arguments).succeeded) ?? false
    }

    public func installHelper() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try installHelperBlocking() })
            }
        }
    }

    public func setSleepDisabled(_ disabled: Bool) throws {
        try runChecked(Self.sudoPath, ["-n"] + SudoersRule.command(disabled: disabled))
    }

    public func isSleepDisabled() throws -> Bool {
        let output = try runChecked(SudoersRule.pmsetPath, ["-g"]).stdout
        guard let disabled = Self.parseSleepDisabled(pmsetOutput: output) else {
            throw LidSleepError.sleepDisabledStateUnavailable
        }
        return disabled
    }

    static func parseSleepDisabled(pmsetOutput: String) -> Bool? {
        for line in pmsetOutput.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard fields.count >= 2, fields[0] == "SleepDisabled" else { continue }
            switch fields[1] {
            case "0": return false
            case "1": return true
            default: return nil
            }
        }
        return nil
    }

    private func installHelperBlocking() throws {
        let rule = try SudoersRule.text(user: user)
        try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        let staged = stagingDirectory.appendingPathComponent("nonsleep-sudoers-\(UUID().uuidString)")
        try Data(rule.utf8).write(to: staged, options: .atomic)
        defer { try? FileManager.default.removeItem(at: staged) }

        let check = try runner.run(Self.visudoPath, ["-cf", staged.path])
        guard check.succeeded else {
            throw LidSleepError.invalidSudoersRule(check.stdout + check.stderr)
        }

        try runChecked(Self.osascriptPath, ["-e", Self.installScript(stagedPath: staged.path)])

        guard isHelperInstalled() else { throw LidSleepError.helperNotInstalled }
    }

    // The rule is installed under a dotted name first: sudo's includedir skips names containing
    // a dot, so a half-written or invalid file is never live. It is re-checked as root before the rename.
    static func installScript(stagedPath: String) -> String {
        let target = SudoersRule.installPath
        let pending = (target as NSString).deletingLastPathComponent + "/.nonsleep.pending"
        let shell = [
            "/bin/mkdir -p /etc/sudoers.d",
            "/usr/bin/install -m 0440 -o root -g wheel \(stagedPath.shellQuoted) \(pending.shellQuoted)",
            "\(visudoPath) -cf \(pending.shellQuoted)",
            "/bin/mv -f \(pending.shellQuoted) \(target.shellQuoted)",
        ].joined(separator: " && ") + " || { /bin/rm -f \(pending.shellQuoted); exit 1; }"
        let escaped = shell
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "do shell script \"\(escaped)\" with administrator privileges"
    }

    @discardableResult
    private func runChecked(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        let result = try runner.run(executable, arguments)
        guard result.succeeded else {
            throw LidSleepError.commandFailed(
                command: ([executable] + arguments).joined(separator: " "),
                status: result.status,
                stderr: result.stderr
            )
        }
        return result
    }
}
