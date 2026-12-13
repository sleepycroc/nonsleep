import AppKit
import NonSleepCore
import SwiftUI

/// The classic dropdown presentation: the popover's actions as plain menu items.
/// The two timers that need typing, minutes and a clock time, are only in the popover.
struct ClassicMenuView: View {
    @ObservedObject var model: MenuBarModel
    @Binding var presentation: MenuBarPresentation

    var body: some View {
        Text(model.status.line)
        if let reason = model.engine.blockedReason {
            Text(reason.menuLine)
        }
        if let problem = model.problem {
            Text(problem.message)
            Button("오류 닫기") { model.dismissProblem() }
        }
        Divider()

        Button(model.isOn ? "끄기" : "켜기") { model.togglePower() }
            .disabled(!model.canTogglePower)
        Divider()

        ForEach(KeepAwakeTarget.allCases, id: \.self) { target in
            Toggle(target.menuTitle, isOn: model.binding(for: target))
                .disabled(!model.canToggle(target))
        }
        Menu(model.timerMenuTitle) {
            ClassicTimerMenuItems(model: model)
        }
        if !model.engine.isHelperInstalled {
            Button(model.helperInstallTitle) {
                Task { await model.installLidHelper() }
            }
            .disabled(model.isInstallingHelper)
        }
        Divider()

        Section("활성 규칙") {
            if model.activeRules.isEmpty {
                Text("활성 규칙 없음")
            } else {
                ForEach(model.activeRules) { rule in
                    Text(model.engine.isAutoPaused ? "\(rule.name) (일시 중지)" : rule.name)
                }
            }
        }
        Divider()

        Button("팝오버로 보기") { presentation = .popover }
        OpenSettingsButton()
        Divider()

        Button("NonSleep 종료") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// The timer submenu's items, apart from the menu so they can be rendered without opening it.
struct ClassicTimerMenuItems: View {
    @ObservedObject var model: MenuBarModel

    var body: some View {
        ForEach(MenuBarModel.quickTimerChoices, id: \.self) { choice in
            Toggle(model.title(for: choice), isOn: Binding(
                get: { model.selectedTimer == choice },
                set: { _ in model.selectTimer(choice) }
            ))
        }
    }
}
