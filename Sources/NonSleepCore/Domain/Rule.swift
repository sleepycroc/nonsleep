import Foundation

public struct ProcessIdentity: Codable, Hashable, Sendable {
    public var pid: Int32
    public var startTime: Date

    public init(pid: Int32, startTime: Date) {
        self.pid = pid
        self.startTime = startTime
    }
}

public enum RuleCondition: Codable, Hashable, Sendable {
    case appRunning(bundleID: String, displayName: String)
    case processRunning(process: ProcessIdentity, name: String)
    case schedule(WeeklySchedule)
}

public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var condition: RuleCondition
    public var targets: Set<KeepAwakeTarget>

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        condition: RuleCondition,
        targets: Set<KeepAwakeTarget>
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.condition = condition
        self.targets = targets
    }
}
