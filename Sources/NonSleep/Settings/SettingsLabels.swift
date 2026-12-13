import Foundation
import NonSleepCore

extension KeepAwakeTarget {
    var settingsTitle: String {
        switch self {
        case .display: "화면 켜두기·잠금 방지"
        case .system: "시스템"
        case .lidClosed: "덮개 닫아도"
        case .disk: "디스크"
        }
    }

    var shortTitle: String {
        switch self {
        case .display: "화면"
        case .system: "시스템"
        case .lidClosed: "덮개"
        case .disk: "디스크"
        }
    }
}

extension Set<KeepAwakeTarget> {
    var settingsSummary: String {
        KeepAwakeTarget.allCases.filter(contains).map(\.shortTitle).joined(separator: ", ")
    }
}

enum SettingsText {
    /// Indexed by Calendar weekday - 1 (1 = Sunday).
    static let weekdaySymbols = ["일", "월", "화", "수", "목", "금", "토"]

    static func time(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    static func weekdays(_ days: Set<Int>) -> String {
        switch days {
        case Set(1...7): "매일"
        case Set(2...6): "평일"
        case [1, 7]: "주말"
        default: (1...7).filter(days.contains).map { weekdaySymbols[$0 - 1] }.joined(separator: "·")
        }
    }
}

extension RuleCondition {
    var settingsSymbol: String {
        switch self {
        case .appRunning: "macwindow"
        case .processRunning: "terminal"
        case .schedule: "calendar"
        }
    }

    var settingsSummary: String {
        switch self {
        case let .appRunning(_, displayName):
            "\(displayName) 실행 중"
        case let .processRunning(process, name):
            "\(name) (PID \(process.pid)) 실행 중"
        case let .schedule(schedule):
            "\(SettingsText.weekdays(schedule.weekdays)) · " + (schedule.isAllDay
                ? "하루 종일"
                : "\(SettingsText.time(schedule.startMinute))–\(schedule.crossesMidnight ? "다음 날 " : "")\(SettingsText.time(schedule.endMinute))")
        }
    }
}
