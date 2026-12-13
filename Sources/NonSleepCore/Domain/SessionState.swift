import Foundation

public struct ManualSession: Codable, Hashable, Sendable {
    public var targets: Set<KeepAwakeTarget>
    public var endsAt: Date?

    public init(targets: Set<KeepAwakeTarget>, endsAt: Date? = nil) {
        self.targets = targets
        self.endsAt = endsAt
    }

    public func isExpired(at now: Date) -> Bool {
        guard let endsAt else { return false }
        return now >= endsAt
    }
}

public struct AutoPause: Codable, Hashable, Sendable {
    public var pausedRuleIDs: Set<UUID>

    public init(pausedRuleIDs: Set<UUID>) {
        self.pausedRuleIDs = pausedRuleIDs
    }
}

public enum ThermalLevel: Int, Codable, Comparable, CaseIterable, Sendable {
    case nominal
    case fair
    case serious
    case critical

    public static func < (lhs: ThermalLevel, rhs: ThermalLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct PowerSnapshot: Codable, Hashable, Sendable {
    public var isOnBattery: Bool
    public var batteryPercent: Int?
    public var thermal: ThermalLevel

    public init(isOnBattery: Bool, batteryPercent: Int?, thermal: ThermalLevel) {
        self.isOnBattery = isOnBattery
        self.batteryPercent = batteryPercent
        self.thermal = thermal
    }
}
