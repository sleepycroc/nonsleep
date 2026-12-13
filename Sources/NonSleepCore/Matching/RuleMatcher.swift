import Foundation

public struct ConditionContext: Hashable, Sendable {
    public var now: Date
    public var runningBundleIDs: Set<String>
    public var liveProcesses: Set<ProcessIdentity>

    public init(now: Date, runningBundleIDs: Set<String> = [], liveProcesses: Set<ProcessIdentity> = []) {
        self.now = now
        self.runningBundleIDs = runningBundleIDs
        self.liveProcesses = liveProcesses
    }
}

public enum RuleMatcher {
    public static func activeRuleIDs(rules: [Rule], context: ConditionContext, calendar: Calendar) -> Set<UUID> {
        Set(
            rules
                .filter { $0.isEnabled && isSatisfied($0.condition, in: context, calendar: calendar) }
                .map(\.id)
        )
    }

    private static func isSatisfied(_ condition: RuleCondition, in context: ConditionContext, calendar: Calendar) -> Bool {
        switch condition {
        case let .appRunning(bundleID, _):
            return context.runningBundleIDs.contains(bundleID)
        case let .processRunning(process, _):
            // Matching both pid and start time keeps a reused pid from reviving the rule.
            return context.liveProcesses.contains(process)
        case let .schedule(schedule):
            return schedule.contains(context.now, calendar: calendar)
        }
    }
}
