import Foundation
import NonSleepCore
import NonSleepSystem
import Testing
@testable import NonSleep

@Suite struct SettingsRuleDraftTests {
    static let id = UUID()
    static let app = AppChoice(bundleID: "com.apple.FinalCut", displayName: "Final Cut Pro")
    static let process = RunningProcessList.Entry(
        identity: ProcessIdentity(pid: 4242, startTime: Date(timeIntervalSince1970: 1_000)),
        name: "xcodebuild"
    )

    static func draft(_ kind: RuleConditionKind) -> RuleDraft {
        var draft = RuleDraft()
        draft.name = "규칙"
        draft.kind = kind
        draft.app = app
        draft.process = process
        return draft
    }

    @Test func emptyNameIsRejected() {
        var draft = Self.draft(.app)
        draft.name = "   "
        #expect(throws: RuleDraftError.emptyName) { try draft.makeRule(id: Self.id) }
    }

    @Test func scheduleWithoutWeekdaysIsRejected() {
        var draft = Self.draft(.schedule)
        draft.weekdays = []
        #expect(throws: RuleDraftError.noWeekdays) { try draft.makeRule(id: Self.id) }
    }

    @Test func noTargetsIsRejected() {
        var draft = Self.draft(.app)
        draft.targets = []
        #expect(throws: RuleDraftError.noTargets) { try draft.makeRule(id: Self.id) }
    }

    @Test func appKindWithoutAppIsRejected() {
        var draft = Self.draft(.app)
        draft.app = nil
        #expect(throws: RuleDraftError.noAppSelected) { try draft.makeRule(id: Self.id) }
    }

    @Test func processKindWithoutProcessIsRejected() {
        var draft = Self.draft(.process)
        draft.process = nil
        #expect(throws: RuleDraftError.noProcessSelected) { try draft.makeRule(id: Self.id) }
    }

    @Test func timedScheduleWithEqualStartAndEndIsRejected() {
        var draft = Self.draft(.schedule)
        draft.startMinute = 600
        draft.endMinute = 600
        #expect(throws: RuleDraftError.invalidSchedule) { try draft.makeRule(id: Self.id) }
    }

    @Test func scheduleMinuteOutOfRangeIsRejected() {
        var draft = Self.draft(.schedule)
        draft.endMinute = 24 * 60
        #expect(throws: RuleDraftError.invalidSchedule) { try draft.makeRule(id: Self.id) }
    }

    @Test func appDraftMakesAnAppRuleWithTrimmedName() throws {
        var draft = Self.draft(.app)
        draft.name = "  편집  "
        draft.targets = [.display, .disk]

        let rule = try draft.makeRule(id: Self.id)

        #expect(rule == Rule(
            id: Self.id,
            name: "편집",
            condition: .appRunning(bundleID: "com.apple.FinalCut", displayName: "Final Cut Pro"),
            targets: [.display, .disk]
        ))
    }

    @Test func processDraftMakesAProcessRule() throws {
        let rule = try Self.draft(.process).makeRule(id: Self.id)

        #expect(rule.condition == .processRunning(process: Self.process.identity, name: "xcodebuild"))
    }

    @Test func timedScheduleDraftMakesAScheduleRule() throws {
        var draft = Self.draft(.schedule)
        draft.weekdays = [2, 4]
        draft.startMinute = 22 * 60
        draft.endMinute = 6 * 60

        let rule = try draft.makeRule(id: Self.id)

        #expect(rule.condition == .schedule(try WeeklySchedule(weekdays: [2, 4], startMinute: 1320, endMinute: 360)))
    }

    @Test func allDayScheduleIgnoresTheTimes() throws {
        var draft = Self.draft(.schedule)
        draft.isAllDay = true
        draft.startMinute = 600
        draft.endMinute = 600

        let rule = try draft.makeRule(id: Self.id)

        guard case let .schedule(schedule) = rule.condition else {
            Issue.record("expected a schedule, got \(rule.condition)")
            return
        }
        #expect(schedule.isAllDay)
    }

    @Test(arguments: RuleConditionKind.allCases)
    func editingARuleRoundTripsThroughTheDraft(kind: RuleConditionKind) throws {
        var draft = Self.draft(kind)
        draft.isEnabled = false
        let rule = try draft.makeRule(id: Self.id)

        #expect(try RuleDraft(rule: rule).makeRule(id: Self.id) == rule)
    }

    @Test func appChoiceReadsTheBundleIdentifierOfAnApp() throws {
        let appURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("nonsleep-settings-\(UUID().uuidString)")
            .appendingPathComponent("Sample.app")
        let contents = appURL.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.sample", "CFBundleName": "Sample"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        defer { try? FileManager.default.removeItem(at: appURL.deletingLastPathComponent()) }

        #expect(AppChoice(appURL: appURL) == AppChoice(bundleID: "com.example.sample", displayName: "Sample"))
        #expect(AppChoice(appURL: appURL.deletingLastPathComponent()) == nil)
    }
}
