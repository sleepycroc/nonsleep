import Foundation
import Testing
@testable import NonSleepCore

@Suite("RuleMatcher")
struct MatchingRuleMatcherTests {
    let launchTime = Date(timeIntervalSince1970: 1_800_000_000)

    func rule(_ condition: RuleCondition, isEnabled: Bool = true) -> Rule {
        Rule(name: "rule", isEnabled: isEnabled, condition: condition, targets: [.system])
    }

    func active(_ rules: [Rule], _ context: ConditionContext) -> Set<UUID> {
        RuleMatcher.activeRuleIDs(rules: rules, context: context, calendar: seoulCalendar)
    }

    @Test func appRuleFollowsRunningBundleIDs() {
        let xcode = rule(.appRunning(bundleID: "com.apple.dt.Xcode", displayName: "Xcode"))
        #expect(active([xcode], ConditionContext(now: december(4, 12, 0), runningBundleIDs: ["com.apple.dt.Xcode"])) == [xcode.id])
        #expect(active([xcode], ConditionContext(now: december(4, 12, 0), runningBundleIDs: ["com.apple.Safari"])).isEmpty)
    }

    @Test func processRuleRequiresMatchingPidAndStartTime() {
        let process = ProcessIdentity(pid: 4242, startTime: launchTime)
        let build = rule(.processRunning(process: process, name: "make"))
        let now = december(4, 12, 0)

        #expect(active([build], ConditionContext(now: now, liveProcesses: [process])) == [build.id])

        let reusedPid = ProcessIdentity(pid: 4242, startTime: launchTime.addingTimeInterval(60))
        #expect(active([build], ConditionContext(now: now, liveProcesses: [reusedPid])).isEmpty)

        let otherPid = ProcessIdentity(pid: 4243, startTime: launchTime)
        #expect(active([build], ConditionContext(now: now, liveProcesses: [otherPid])).isEmpty)
    }

    @Test func scheduleRuleUsesContextNow() throws {
        let schedule = try WeeklySchedule(weekdays: [Weekday.friday], startMinute: 22 * 60, endMinute: 2 * 60)
        let night = rule(.schedule(schedule))
        #expect(active([night], ConditionContext(now: december(5, 1, 0))) == [night.id])
        #expect(active([night], ConditionContext(now: december(5, 2, 0))).isEmpty)
    }

    @Test func disabledRuleIsNeverActive() {
        let xcode = rule(.appRunning(bundleID: "com.apple.dt.Xcode", displayName: "Xcode"), isEnabled: false)
        #expect(active([xcode], ConditionContext(now: december(4, 12, 0), runningBundleIDs: ["com.apple.dt.Xcode"])).isEmpty)
    }

    @Test func returnsExactlyTheSatisfiedEnabledRules() throws {
        let process = ProcessIdentity(pid: 7, startTime: launchTime)
        let app = rule(.appRunning(bundleID: "com.apple.dt.Xcode", displayName: "Xcode"))
        let missingApp = rule(.appRunning(bundleID: "com.apple.Music", displayName: "Music"))
        let proc = rule(.processRunning(process: process, name: "ffmpeg"))
        let disabledProc = rule(.processRunning(process: process, name: "ffmpeg"), isEnabled: false)
        let office = rule(.schedule(try WeeklySchedule(weekdays: Set(2...6), startMinute: 9 * 60, endMinute: 18 * 60)))

        let context = ConditionContext(
            now: december(4, 10, 0),
            runningBundleIDs: ["com.apple.dt.Xcode"],
            liveProcesses: [process]
        )
        #expect(active([app, missingApp, proc, disabledProc, office], context) == [app.id, proc.id, office.id])
    }
}
