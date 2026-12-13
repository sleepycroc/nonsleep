public enum SafetyReason: Hashable, Sendable {
    case lowBattery(percent: Int)
    case thermal(ThermalLevel)
}

public struct SafetyVerdict: Hashable, Sendable {
    public var allowed: Set<KeepAwakeTarget>
    public var blockedReason: SafetyReason?

    public init(allowed: Set<KeepAwakeTarget>, blockedReason: SafetyReason?) {
        self.allowed = allowed
        self.blockedReason = blockedReason
    }
}

public enum SafetyPolicy {
    public static func evaluate(
        targets: Set<KeepAwakeTarget>,
        power: PowerSnapshot,
        batteryFloorPercent: Int
    ) -> SafetyVerdict {
        guard targets.contains(.lidClosed),
              let reason = blockingReason(power: power, batteryFloorPercent: batteryFloorPercent)
        else {
            return SafetyVerdict(allowed: targets, blockedReason: nil)
        }
        return SafetyVerdict(allowed: targets.subtracting([.lidClosed]), blockedReason: reason)
    }

    private static func blockingReason(power: PowerSnapshot, batteryFloorPercent: Int) -> SafetyReason? {
        if power.thermal >= .serious {
            return .thermal(power.thermal)
        }
        if power.isOnBattery, let percent = power.batteryPercent, percent <= batteryFloorPercent {
            return .lowBattery(percent: percent)
        }
        return nil
    }
}
