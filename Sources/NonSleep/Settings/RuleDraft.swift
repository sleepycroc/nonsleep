import Foundation
import NonSleepCore
import NonSleepSystem

enum RuleConditionKind: String, CaseIterable, Identifiable, Sendable {
    case app
    case process
    case schedule

    var id: Self { self }

    var title: String {
        switch self {
        case .app: "앱"
        case .process: "작업"
        case .schedule: "스케줄"
        }
    }
}

struct AppChoice: Hashable, Sendable {
    var bundleID: String
    var displayName: String

    init(bundleID: String, displayName: String) {
        self.bundleID = bundleID
        self.displayName = displayName
    }

    /// Reads an .app bundle's identifier and name; nil when the bundle has no identifier.
    init?(appURL: URL) {
        guard let bundle = Bundle(url: appURL), let bundleID = bundle.bundleIdentifier else { return nil }
        let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? appURL.deletingPathExtension().lastPathComponent
        self.init(bundleID: bundleID, displayName: name)
    }
}

enum RuleDraftError: Error, Equatable, Sendable {
    case emptyName
    case noWeekdays
    case noTargets
    case noAppSelected
    case noProcessSelected
    case invalidSchedule

    var message: String {
        switch self {
        case .emptyName: "이름을 입력하세요."
        case .noWeekdays: "요일을 하나 이상 고르세요."
        case .noTargets: "켜둘 대상을 하나 이상 고르세요."
        case .noAppSelected: "앱을 고르세요."
        case .noProcessSelected: "작업을 고르세요."
        case .invalidSchedule: "시작과 끝 시각이 같습니다. 하루 종일이면 '하루 종일'을 켜세요."
        }
    }
}

/// The editable form of a rule; validation lives here so the editor view only binds fields.
struct RuleDraft: Equatable, Sendable {
    var name = ""
    var isEnabled = true
    var kind: RuleConditionKind = .app
    var app: AppChoice?
    var process: RunningProcessList.Entry?
    var weekdays: Set<Int> = Set(2...6)
    var isAllDay = false
    var startMinute = 9 * 60
    var endMinute = 18 * 60
    var targets: Set<KeepAwakeTarget> = [.display, .system]

    init() {}

    init(rule: Rule) {
        name = rule.name
        isEnabled = rule.isEnabled
        targets = rule.targets
        switch rule.condition {
        case let .appRunning(bundleID, displayName):
            kind = .app
            app = AppChoice(bundleID: bundleID, displayName: displayName)
        case let .processRunning(process, name):
            kind = .process
            self.process = RunningProcessList.Entry(identity: process, name: name)
        case let .schedule(schedule):
            kind = .schedule
            weekdays = schedule.weekdays
            isAllDay = schedule.isAllDay
            if !schedule.isAllDay {
                startMinute = schedule.startMinute
                endMinute = schedule.endMinute
            }
        }
    }

    func makeRule(id: UUID) throws(RuleDraftError) -> Rule {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw RuleDraftError.emptyName }
        let condition = try makeCondition()
        guard !targets.isEmpty else { throw RuleDraftError.noTargets }
        return Rule(id: id, name: trimmedName, isEnabled: isEnabled, condition: condition, targets: targets)
    }

    private func makeCondition() throws(RuleDraftError) -> RuleCondition {
        switch kind {
        case .app:
            guard let app else { throw RuleDraftError.noAppSelected }
            return .appRunning(bundleID: app.bundleID, displayName: app.displayName)
        case .process:
            guard let process else { throw RuleDraftError.noProcessSelected }
            return .processRunning(process: process.identity, name: process.name)
        case .schedule:
            guard !weekdays.isEmpty else { throw RuleDraftError.noWeekdays }
            // WeeklySchedule reads equal start and end as all day, so a timed range needs two different times.
            guard isAllDay || startMinute != endMinute else { throw RuleDraftError.invalidSchedule }
            do {
                return .schedule(try WeeklySchedule(
                    weekdays: weekdays,
                    startMinute: isAllDay ? 0 : startMinute,
                    endMinute: isAllDay ? 0 : endMinute
                ))
            } catch {
                throw RuleDraftError.invalidSchedule
            }
        }
    }
}
