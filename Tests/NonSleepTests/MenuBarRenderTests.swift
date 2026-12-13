import NonSleepCore
import SwiftUI
import Testing
@testable import NonSleep

/// Draws both presentations to PNG files so the UI can be looked at without touching the screen.
/// Each test prints the path it wrote.
@MainActor
@Suite struct MenuBarRenderTests {
    let harness = EngineHarness()

    @Test func popoverWhileOff() throws {
        harness.lid.helperInstalled = false
        let model = harness.menuBarModel()

        try expectRender(of: popover(model), named: "popover-off")
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func popoverOnWithTimer(colorScheme: ColorScheme) throws {
        let model = try harness.menuBarModelWithActiveRules()
        model.setUntilHour(15)
        model.setUntilMinute(30)
        model.selectTimer(.untilTime)

        let name = colorScheme == .dark ? "popover-on-timer-dark" : "popover-on-timer"
        try expectRender(of: popover(model), named: name, colorScheme: colorScheme)
    }

    @Test func popoverWithLidBlockedByLowBattery() throws {
        harness.power.current = PowerSnapshot(isOnBattery: true, batteryPercent: 12, thermal: .nominal)
        let model = harness.menuBarModel()
        model.togglePower()
        model.setTarget(.lidClosed, isSelected: true)
        #expect(model.engine.blockedReason == .lowBattery(percent: 12))

        try expectRender(of: popover(model), named: "popover-lid-blocked")
    }

    @Test func popoverWithPausedRulesAndAnError() throws {
        harness.lid.enableError = FakeFailure()
        let model = try harness.menuBarModelWithActiveRules()
        model.setTarget(.lidClosed, isSelected: true)
        model.togglePower()
        #expect(model.engine.isAutoPaused)
        #expect(model.problem != nil)

        try expectRender(of: popover(model), named: "popover-paused-error")
    }

    /// Everything that can show at once, to see that long text is cut short instead of pushing the layout apart.
    @Test func popoverAtItsFullest() throws {
        harness.lid.helperInstalled = false
        let allDay = try WeeklySchedule(weekdays: Set(1...7), startMinute: 0, endMinute: 0)
        let rules = (1...5).map { number in
            Rule(
                name: "밤샘 렌더링 작업 \(number)번이 끝날 때까지 깨어 있기",
                condition: .schedule(allDay),
                targets: Set(KeepAwakeTarget.allCases)
            )
        }
        let model = harness.menuBarModel(config: NonSleepConfig(rules: rules))
        harness.power.emit(PowerSnapshot(isOnBattery: true, batteryPercent: 12, thermal: .nominal))
        #expect(model.engine.blockedReason != nil)
        #expect(model.problem != nil)

        try expectRender(of: popover(model), named: "popover-fullest")
    }

    @Test func classicMenu() throws {
        let model = try harness.menuBarModelWithActiveRules()
        model.selectTimer(.preset(.oneHour))

        try expectRender(of: classicMenu(model), named: "classic-menu")
    }

    private func popover(_ model: MenuBarModel) -> some View {
        PopoverView(model: model, presentation: .constant(.popover))
    }

    /// Menu items have no look of their own outside a menu, so they are laid out as a column, with a check
    /// mark standing in for the menu's own, and the timer submenu is unfolded beside it.
    private func classicMenu(_ model: MenuBarModel) -> some View {
        HStack(alignment: .top, spacing: MenuBarTheme.Spacing.l) {
            menuColumn {
                ClassicMenuView(model: model, presentation: .constant(.menu))
            }
            .frame(width: MenuBarTheme.Size.popoverWidth, alignment: .leading)
            menuColumn {
                Text("타이머 하위 메뉴")
                    .foregroundStyle(MenuBarTheme.Palette.textSecondary)
                ClassicTimerMenuItems(model: model)
            }
        }
        .buttonStyle(.plain)
        .toggleStyle(MenuItemToggleStyle())
        .menuStyle(.button)
        .padding(MenuBarTheme.Spacing.l)
    }

    private func menuColumn<Items: View>(@ViewBuilder items: () -> Items) -> some View {
        VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.s) {
            items()
        }
        .padding(.leading, MenuItemToggleStyle.checkColumn)
    }

    private func expectRender(of view: some View, named name: String, colorScheme: ColorScheme = .light) throws {
        let render = try MenuBarRender.png(of: view, named: name, colorScheme: colorScheme)

        #expect(render.pixelWidth > 0)
        #expect(render.pixelHeight > 0)
        #expect(FileManager.default.fileExists(atPath: render.url.path))
    }
}

/// Hangs the check mark in a gutter left of the titles, as a menu does, so every row starts at the same place.
private struct MenuItemToggleStyle: ToggleStyle {
    static let checkColumn = MenuBarTheme.Size.symbolColumn

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(alignment: .leading) {
                Image(systemName: "checkmark")
                    .opacity(configuration.isOn ? 1 : 0)
                    .offset(x: -Self.checkColumn)
            }
    }
}
