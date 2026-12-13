public enum SudoersRuleError: Error, Equatable {
    case invalidUsername(String)
}

public enum SudoersRule {
    public static let pmsetPath = "/usr/bin/pmset"
    public static let installPath = "/etc/sudoers.d/nonsleep"

    public static func command(disabled: Bool) -> [String] {
        [pmsetPath, "-a", "disablesleep", disabled ? "1" : "0"]
    }

    public static func text(user: String) throws -> String {
        try validate(user: user)
        let commands = [false, true].map { command(disabled: $0).joined(separator: " ") }
        return """
            # Installed by NonSleep: allows only toggling lid-closed sleep.
            \(user) ALL=(root) NOPASSWD: \(commands.joined(separator: ", "))

            """
    }

    static func validate(user: String) throws {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !user.isEmpty, user != "ALL", user.allSatisfy({ allowed.contains($0) }) else {
            throw SudoersRuleError.invalidUsername(user)
        }
    }
}
