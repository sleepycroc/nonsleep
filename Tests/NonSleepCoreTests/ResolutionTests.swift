import Foundation
import Testing
@testable import NonSleepCore

struct ResolutionTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    func rule(
        _ targets: Set<KeepAwakeTarget>,
        enabled: Bool = true
    ) -> Rule {
        Rule(
            name: "r",
            isEnabled: enabled,
            condition: .appRunning(bundleID: "com.example", displayName: "Example"),
            targets: targets
        )
    }

    @Test func emptyInputResolvesToNothing() {
        let result = KeepAwakeResolver.resolve(
            rules: [], activeRuleIDs: [], manual: nil, pause: nil, now: now)
        #expect(result.targets.isEmpty)
        #expect(result.sources.isEmpty)
    }

    @Test func activeRulesAreUnioned() {
        let a = rule([.display, .system])
        let b = rule([.system, .disk])
        let result = KeepAwakeResolver.resolve(
            rules: [a, b], activeRuleIDs: [a.id, b.id], manual: nil, pause: nil, now: now)
        #expect(result.targets == [.display, .system, .disk])
        #expect(result.sources[.system] == [.rule(a.id), .rule(b.id)])
        #expect(result.sources[.disk] == [.rule(b.id)])
    }

    @Test func inactiveRulesContributeNothing() {
        let a = rule([.display])
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [], manual: nil, pause: nil, now: now)
        #expect(result.targets.isEmpty)
    }

    @Test func disabledRuleIsIgnoredEvenIfListedActive() {
        let a = rule([.display], enabled: false)
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: nil, pause: nil, now: now)
        #expect(result.targets.isEmpty)
    }

    @Test func activeIDWithoutMatchingRuleIsIgnored() {
        let result = KeepAwakeResolver.resolve(
            rules: [], activeRuleIDs: [UUID()], manual: nil, pause: nil, now: now)
        #expect(result.targets.isEmpty)
    }

    @Test func manualAddsToAutomaticTargets() {
        let a = rule([.disk])
        let manual = ManualSession(targets: [.display, .system])
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: manual, pause: nil, now: now)
        #expect(result.targets == [.display, .system, .disk])
        #expect(result.sources[.display] == [.manual])
    }

    @Test func overlappingTargetRecordsBothSources() {
        let a = rule([.display])
        let manual = ManualSession(targets: [.display])
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: manual, pause: nil, now: now)
        #expect(result.sources[.display] == [.manual, .rule(a.id)])
    }

    @Test func pauseSuppressesAutomaticButNotManual() {
        let a = rule([.disk])
        let pause = AutoPause(pausedRuleIDs: [a.id])
        let manual = ManualSession(targets: [.display])
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: manual, pause: pause, now: now)
        #expect(result.targets == [.display])
    }

    @Test func pauseWithoutManualResolvesToNothing() {
        let a = rule([.disk])
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: nil,
            pause: AutoPause(pausedRuleIDs: [a.id]), now: now)
        #expect(result.targets.isEmpty)
    }

    @Test func expiredManualIsIgnored() {
        let a = rule([.disk])
        let manual = ManualSession(targets: [.display], endsAt: now)
        let result = KeepAwakeResolver.resolve(
            rules: [a], activeRuleIDs: [a.id], manual: manual, pause: nil, now: now)
        #expect(result.targets == [.disk])
    }

    @Test func unexpiredTimedManualCounts() {
        let manual = ManualSession(targets: [.display], endsAt: now.addingTimeInterval(1))
        let result = KeepAwakeResolver.resolve(
            rules: [], activeRuleIDs: [], manual: manual, pause: nil, now: now)
        #expect(result.targets == [.display])
    }

    @Test func manualOffPausesExactlyTheActiveRules() {
        let ids: Set<UUID> = [UUID(), UUID()]
        #expect(KeepAwakeResolver.pauseAfterManualOff(activeRuleIDs: ids).pausedRuleIDs == ids)
    }

    @Test func manualOffWithNoActiveRulesGivesEmptyPause() {
        let pause = KeepAwakeResolver.pauseAfterManualOff(activeRuleIDs: [])
        #expect(pause.pausedRuleIDs.isEmpty)
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: []) == pause)
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: [UUID()]) == nil)
    }

    @Test func pauseHoldsWhileActiveSetIsUnchanged() {
        let ids: Set<UUID> = [UUID(), UUID()]
        let pause = AutoPause(pausedRuleIDs: ids)
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: ids) == pause)
    }

    @Test func pauseReleasesWhenActiveSetGrowsOrShrinks() {
        let a = UUID(), b = UUID()
        let pause = AutoPause(pausedRuleIDs: [a])
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: [a, b]) == nil)
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: []) == nil)
        #expect(KeepAwakeResolver.updatedPause(pause, activeRuleIDs: [b]) == nil)
    }
}
