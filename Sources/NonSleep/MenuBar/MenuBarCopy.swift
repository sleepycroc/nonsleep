import Foundation
import NonSleepCore

// Korean wording and symbols for the values the menu bar UI shows, kept in one place so the popover
// and the classic menu say the same thing.

/// 24-hour clock text such as "15:30".
enum MenuBarClock {
    static func text(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }

    static func text(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return text(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    static func text(minuteOfDay: Int) -> String {
        text(hour: minuteOfDay / 60, minute: minuteOfDay % 60)
    }
}

extension KeepAwakeTarget {
    var title: String {
        switch self {
        case .display: "화면"
        case .system: "시스템"
        case .lidClosed: "덮개"
        case .disk: "디스크"
        }
    }

    /// What picking the target does, worded to follow the title.
    var caption: String {
        switch self {
        case .display: "켜두기 · 잠금 방지"
        case .system: "잠자기 방지"
        case .lidClosed: "닫아도 깨어 있기"
        case .disk: "잠자기 방지"
        }
    }

    var menuTitle: String { "\(title) \(caption)" }

    var symbolName: String {
        switch self {
        case .display: "display"
        case .system: "cpu"
        case .lidClosed: "laptopcomputer"
        case .disk: "internaldrive"
        }
    }
}

extension Set<KeepAwakeTarget> {
    /// The targets' names in their fixed order, e.g. "화면, 시스템".
    var listedTitles: String {
        KeepAwakeTarget.allCases.filter { contains($0) }.map(\.title).joined(separator: ", ")
    }
}

extension ManualTimer.Preset {
    var title: String {
        minutes < 60 ? "\(minutes)분" : "\(minutes / 60)시간"
    }
}

extension SafetyReason {
    static let bannerTitle = "덮개 모드 일시 중단"

    var explanation: String {
        switch self {
        case let .lowBattery(percent): "배터리가 \(percent)%입니다. 전원을 연결하면 다시 켜집니다."
        case .thermal: "Mac이 뜨겁습니다. 식으면 다시 켜집니다."
        }
    }

    var menuLine: String {
        switch self {
        case let .lowBattery(percent): "\(Self.bannerTitle) · 배터리 \(percent)%"
        case .thermal: "\(Self.bannerTitle) · 발열"
        }
    }
}

extension EngineError {
    var message: String {
        switch self {
        case .configUnreadable: "설정 파일을 읽지 못해 기본값으로 시작했습니다"
        case .configSaveFailed: "설정을 저장하지 못했습니다"
        case .assertionFailed: "잠자기 방지를 적용하지 못했습니다"
        case .lidModeFailed: "덮개 모드를 전환하지 못했습니다"
        case .lidHelperMissing: "덮개 모드를 쓰려면 권한을 설치해야 합니다"
        case .lidRestoreFailed: "이전 덮개 모드를 되돌리지 못했습니다"
        case .helperInstallFailed: "덮개 모드 권한을 설치하지 못했습니다"
        }
    }

    var technicalDetail: String? {
        switch self {
        case let .configUnreadable(detail), let .configSaveFailed(detail), let .assertionFailed(detail),
             let .lidModeFailed(detail), let .lidRestoreFailed(detail), let .helperInstallFailed(detail):
            detail
        case .lidHelperMissing:
            nil
        }
    }
}

extension Rule {
    var conditionSummary: String {
        switch condition {
        case let .appRunning(_, displayName): "\(displayName) 실행 중"
        case let .processRunning(_, name): "\(name) 프로세스 실행 중"
        case let .schedule(schedule): schedule.summary
        }
    }
}

extension WeeklySchedule {
    /// Days and hours in one phrase, e.g. "평일 · 09:00–17:00".
    var summary: String {
        let hours = isAllDay
            ? "종일"
            : "\(MenuBarClock.text(minuteOfDay: startMinute))–\(MenuBarClock.text(minuteOfDay: endMinute))"
        return "\(daysSummary) · \(hours)"
    }

    private var daysSummary: String {
        if weekdays == Set(Self.validWeekdays) { return "매일" }
        if weekdays == [2, 3, 4, 5, 6] { return "평일" }
        if weekdays == [1, 7] { return "주말" }
        // Calendar weekdays count from Sunday; the list reads Monday first.
        let symbols = ["일", "월", "화", "수", "목", "금", "토"]
        return [2, 3, 4, 5, 6, 7, 1].filter { weekdays.contains($0) }.map { symbols[$0 - 1] }.joined(separator: "·")
    }
}
