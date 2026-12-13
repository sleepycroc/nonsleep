import Foundation
import NonSleepCore

/// The one-line answer to "is the Mac being kept awake, and why", with a second line of detail.
struct MenuBarStatus: Equatable {
    /// Whether anything is being kept awake right now.
    let isAwake: Bool
    let line: String
    let detail: String

    @MainActor
    init(engine: AppEngine, calendar: Calendar) {
        isAwake = !engine.targets.isEmpty
        guard isAwake else {
            if engine.blockedReason != nil {
                line = "꺼짐 · 덮개 모드 일시 중단"
                detail = "안전 조건이 풀리면 다시 켜집니다"
            } else if engine.isAutoPaused, !engine.activeRuleIDs.isEmpty {
                // Turning off always leaves a pause behind; it only explains anything while it holds rules back.
                line = "꺼짐 · 규칙 일시 중지"
                detail = "조건이 바뀌면 규칙이 다시 켜집니다"
            } else {
                line = "꺼짐"
                detail = engine.manualDefaultTargets.isEmpty
                    ? "대상을 골라 켜세요"
                    : "켜면 \(engine.manualDefaultTargets.listedTitles) 잠자기를 방지합니다"
            }
            return
        }

        let contributors = engine.sources.values.reduce(into: Set<TargetSource>()) { $0.formUnion($1) }
        var reasons: [String] = []
        if contributors.contains(.manual), let session = engine.manualSession {
            reasons.append(session.endsAt.map { "\(MenuBarClock.text(for: $0, calendar: calendar))까지" } ?? "직접 끌 때까지")
        }
        let ruleNames = engine.rules.filter { contributors.contains(.rule($0.id)) }.map(\.name)
        if !ruleNames.isEmpty {
            reasons.append(ruleNames.joined(separator: ", "))
        }
        line = (["켜짐"] + reasons).joined(separator: " · ")
        detail = "\(engine.targets.listedTitles) 잠자기 방지 중"
    }
}
