import Foundation

public enum KeepAwakeResolver {
    public static func resolve(
        rules: [Rule],
        activeRuleIDs: Set<UUID>,
        manual: ManualSession?,
        pause: AutoPause?,
        now: Date
    ) -> Resolution {
        var sources: [KeepAwakeTarget: Set<TargetSource>] = [:]

        if let manual, !manual.isExpired(at: now) {
            for target in manual.targets {
                sources[target, default: []].insert(.manual)
            }
        }

        if pause == nil {
            for rule in rules where rule.isEnabled && activeRuleIDs.contains(rule.id) {
                for target in rule.targets {
                    sources[target, default: []].insert(.rule(rule.id))
                }
            }
        }

        return Resolution(sources: sources)
    }

    public static func pauseAfterManualOff(activeRuleIDs: Set<UUID>) -> AutoPause {
        AutoPause(pausedRuleIDs: activeRuleIDs)
    }

    public static func updatedPause(_ pause: AutoPause, activeRuleIDs: Set<UUID>) -> AutoPause? {
        pause.pausedRuleIDs == activeRuleIDs ? pause : nil
    }
}
