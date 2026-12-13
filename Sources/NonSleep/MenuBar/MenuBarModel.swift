import Combine
import NonSleepCore
import SwiftUI

enum TimerChoice: Hashable {
    case untilOff
    case preset(ManualTimer.Preset)
    case customMinutes
    case untilTime
}

/// How a number field moves when stepped, and where its values stop.
struct NumberStepping: Equatable {
    let range: ClosedRange<Int>
    let step: Int
    /// Clock fields run past either end round to the other; durations stop there.
    let wraps: Bool

    func clamp(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// The next multiple of `step` above `value`.
    func next(after value: Int) -> Int {
        let candidate = (value / step + 1) * step
        guard candidate > range.upperBound else { return candidate }
        return wraps ? range.lowerBound : range.upperBound
    }

    /// The next multiple of `step` below `value`.
    func previous(before value: Int) -> Int {
        let candidate = value % step == 0 ? value - step : value / step * step
        guard candidate < range.lowerBound else { return candidate }
        return wraps ? range.upperBound / step * step : range.lowerBound
    }
}

struct MenuBarProblem: Equatable {
    let message: String
    let detail: String?
}

/// The state and actions shared by the popover and the classic menu. Every control acts on the engine at
/// once; what is kept here is only what the engine does not know: the typed timer values, and which timer
/// option produced the running session's end time.
@MainActor
final class MenuBarModel: ObservableObject {
    static let customMinutesStepping = NumberStepping(range: ManualTimer.validCustomMinutes, step: 5, wraps: false)
    static let hourStepping = NumberStepping(range: 0...23, step: 1, wraps: true)
    static let minuteStepping = NumberStepping(range: 0...59, step: 5, wraps: true)
    /// The timer options a plain menu can offer; the other two need a number field.
    static let quickTimerChoices = [TimerChoice.untilOff] + ManualTimer.Preset.allCases.map(TimerChoice.preset)

    let engine: AppEngine
    let calendar: Calendar

    @Published private(set) var customMinutes = 45
    @Published private(set) var untilHour = 18
    @Published private(set) var untilMinute = 0
    @Published private(set) var isInstallingHelper = false
    @Published private var timerProblem: MenuBarProblem?

    private var appliedTimer: (choice: TimerChoice, endsAt: Date?)?
    private var engineChanges: AnyCancellable?

    init(engine: AppEngine, calendar: Calendar = .current) {
        self.engine = engine
        self.calendar = calendar
        // Views observe this one object; the engine's changes are passed on so they still redraw.
        engineChanges = engine.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    // MARK: State

    var status: MenuBarStatus { MenuBarStatus(engine: engine, calendar: calendar) }

    /// The manual session, unless it was emptied: a session without targets keeps nothing awake.
    private var session: ManualSession? {
        engine.manualSession.flatMap { $0.targets.isEmpty ? nil : $0 }
    }

    /// On while a manual session runs or rules keep anything awake, so the main button can always end it.
    var isOn: Bool { session != nil || !engine.targets.isEmpty }

    /// Turning on starts with the default targets, so it needs some; turning off always works.
    var canTogglePower: Bool { isOn || !engine.manualDefaultTargets.isEmpty }

    func isSelected(_ target: KeepAwakeTarget) -> Bool {
        session?.targets.contains(target) ?? false
    }

    func needsHelper(for target: KeepAwakeTarget) -> Bool {
        target == .lidClosed && !engine.isHelperInstalled
    }

    /// A target that needs the helper cannot be picked, but one already picked can still be dropped.
    func canToggle(_ target: KeepAwakeTarget) -> Bool {
        isSelected(target) || !needsHelper(for: target)
    }

    /// The highlighted timer option: none while nothing manual runs, or when the end time was not picked here.
    var selectedTimer: TimerChoice? {
        guard let session else { return nil }
        guard let endsAt = session.endsAt else { return .untilOff }
        return appliedTimer?.endsAt == endsAt ? appliedTimer?.choice : nil
    }

    var helperInstallTitle: String {
        isInstallingHelper ? "덮개 모드 권한 설치 중…" : "덮개 모드 권한 설치…"
    }

    var activeRules: [Rule] {
        engine.rules.filter { engine.activeRuleIDs.contains($0.id) }
    }

    var problem: MenuBarProblem? {
        timerProblem ?? engine.lastError.map { MenuBarProblem(message: $0.message, detail: $0.technicalDetail) }
    }

    func title(for choice: TimerChoice) -> String {
        switch choice {
        case .untilOff: "직접 끌 때까지"
        case let .preset(preset): preset.title
        case .customMinutes: "\(customMinutes)분"
        case .untilTime: "\(MenuBarClock.text(hour: untilHour, minute: untilMinute))까지"
        }
    }

    /// Names the running timer on the submenu itself, since a menu shows no selection until it is opened.
    var timerMenuTitle: String {
        selectedTimer.map { "타이머: \(title(for: $0))" } ?? "타이머"
    }

    // MARK: Actions

    func togglePower() {
        if isOn {
            engine.manualOff()
        } else {
            start(targets: nil, timer: .untilOff)
        }
    }

    func binding(for target: KeepAwakeTarget) -> Binding<Bool> {
        Binding(get: { self.isSelected(target) }, set: { self.setTarget(target, isSelected: $0) })
    }

    func setTarget(_ target: KeepAwakeTarget, isSelected: Bool) {
        guard var targets = session?.targets else {
            if isSelected {
                start(targets: [target], timer: .untilOff)
            }
            return
        }
        if isSelected {
            targets.insert(target)
        } else {
            targets.remove(target)
        }
        // Emptying the session, rather than ending it, leaves active rules running; manualOff() would pause them.
        engine.setManualTargets(targets)
    }

    func selectTimer(_ choice: TimerChoice) {
        guard session != nil else {
            start(targets: nil, timer: choice)
            return
        }
        apply(choice) { try engine.setTimer($0) }
    }

    func setCustomMinutes(_ minutes: Int) {
        customMinutes = Self.customMinutesStepping.clamp(minutes)
        reapply(.customMinutes)
    }

    func setUntilHour(_ hour: Int) {
        untilHour = Self.hourStepping.clamp(hour)
        reapply(.untilTime)
    }

    func setUntilMinute(_ minute: Int) {
        untilMinute = Self.minuteStepping.clamp(minute)
        reapply(.untilTime)
    }

    func installLidHelper() async {
        guard !isInstallingHelper else { return }
        isInstallingHelper = true
        await engine.installLidHelper()
        isInstallingHelper = false
    }

    func dismissProblem() {
        if timerProblem != nil {
            timerProblem = nil
        } else {
            engine.dismissError()
        }
    }

    /// `nil` targets start with the engine's defaults.
    private func start(targets: Set<KeepAwakeTarget>?, timer choice: TimerChoice) {
        apply(choice) { try engine.manualOn(targets: targets, timer: $0) }
    }

    /// A changed value takes effect at once only where its option is the one running.
    private func reapply(_ choice: TimerChoice) {
        if selectedTimer == choice {
            selectTimer(choice)
        }
    }

    private func apply(_ choice: TimerChoice, _ change: (ManualTimer?) throws -> Void) {
        do {
            try change(manualTimer(for: choice))
            appliedTimer = (choice, engine.manualSession?.endsAt)
            timerProblem = nil
        } catch {
            timerProblem = MenuBarProblem(message: "타이머를 설정하지 못했습니다", detail: String(describing: error))
        }
    }

    private func manualTimer(for choice: TimerChoice) -> ManualTimer? {
        switch choice {
        case .untilOff: nil
        case let .preset(preset): .preset(preset)
        case .customMinutes: .customMinutes(customMinutes)
        case .untilTime: .until(hour: untilHour, minute: untilMinute)
        }
    }
}
