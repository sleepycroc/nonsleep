import AppKit
import NonSleepCore
import SwiftUI

/// The popover presentation: the status, the main switch, then what to keep awake and for how long.
struct PopoverView: View {
    /// Active rules beyond this many are folded into a count, so the popover keeps a bounded height.
    private static let visibleRuleLimit = 3
    private static let tilesPerRow = 2

    @ObservedObject var model: MenuBarModel
    @Binding var presentation: MenuBarPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.m) {
            StatusHeader(status: model.status)
            notices
            powerButton
            targetsSection
            timerSection
            rulesSection
            Divider()
            footer
        }
        .padding(MenuBarTheme.Spacing.l)
        .frame(width: MenuBarTheme.Size.popoverWidth)
    }

    // MARK: Status and main switch

    @ViewBuilder private var notices: some View {
        let reason = model.engine.blockedReason
        let problem = model.problem
        if reason != nil || problem != nil {
            VStack(spacing: MenuBarTheme.Spacing.s) {
                if let reason {
                    MenuBarBanner(kind: .warning, title: SafetyReason.bannerTitle, message: reason.explanation)
                }
                if let problem {
                    MenuBarBanner(kind: .error, title: problem.message, message: problem.detail) {
                        model.dismissProblem()
                    }
                }
            }
        }
    }

    private var powerButton: some View {
        Button {
            model.togglePower()
        } label: {
            Label(model.isOn ? "끄기" : "켜기", systemImage: "power")
        }
        .buttonStyle(MenuBarPrimaryButtonStyle(isProminent: !model.isOn))
        .disabled(!model.canTogglePower)
    }

    // MARK: Targets

    private var targetsSection: some View {
        section("대상") {
            VStack(spacing: MenuBarTheme.Spacing.s) {
                ForEach(tileRows, id: \.self) { row in
                    HStack(spacing: MenuBarTheme.Spacing.s) {
                        ForEach(row, id: \.self) { target in
                            targetTile(target)
                        }
                    }
                }
                if !model.engine.isHelperInstalled {
                    helperInstallButton
                }
            }
        }
    }

    private var tileRows: [[KeepAwakeTarget]] {
        let targets = KeepAwakeTarget.allCases
        return stride(from: 0, to: targets.count, by: Self.tilesPerRow).map {
            Array(targets[$0..<min($0 + Self.tilesPerRow, targets.count)])
        }
    }

    private func targetTile(_ target: KeepAwakeTarget) -> some View {
        let note = note(for: target)
        return Toggle(target.title, isOn: model.binding(for: target))
            .toggleStyle(MenuBarTileToggleStyle(
                symbolName: target.symbolName,
                isAwake: model.engine.targets.contains(target),
                caption: note.text,
                captionColor: note.color
            ))
            .disabled(!model.canToggle(target))
    }

    /// The line under a tile's title: what picking the target does, unless its state needs saying instead.
    /// A tile shows the manual pick, so a target that rules keep awake, or that the safety policy holds
    /// back, would otherwise look wrong.
    private func note(for target: KeepAwakeTarget) -> (text: String, color: Color) {
        if model.needsHelper(for: target) {
            return ("권한 설치 필요", MenuBarTheme.Palette.textSecondary)
        }
        let isAwake = model.engine.targets.contains(target)
        if model.isSelected(target), !isAwake {
            return ("안전장치로 일시 중단", MenuBarTheme.Palette.warning)
        }
        if !model.isSelected(target), isAwake {
            return ("규칙으로 켜짐", MenuBarTheme.Palette.accent)
        }
        return (target.caption, MenuBarTheme.Palette.textSecondary)
    }

    private var helperInstallButton: some View {
        Button(model.helperInstallTitle) {
            Task { await model.installLidHelper() }
        }
        .buttonStyle(MenuBarControlButtonStyle(fillsWidth: true))
        .disabled(model.isInstallingHelper)
        .help("관리자 암호를 한 번 묻습니다")
    }

    // MARK: Timer

    private var timerSection: some View {
        section("타이머") {
            VStack(spacing: MenuBarTheme.Spacing.xs) {
                timerChip(.untilOff)
                HStack(spacing: MenuBarTheme.Spacing.xs) {
                    ForEach(ManualTimer.Preset.allCases, id: \.self) { preset in
                        timerChip(.preset(preset))
                    }
                }
                timerRow(.customMinutes, title: "직접 입력") {
                    MenuBarNumberField(
                        value: model.customMinutes,
                        stepping: MenuBarModel.customMinutesStepping,
                        digits: 4,
                        accessibilityLabel: "분"
                    ) { model.setCustomMinutes($0) }
                    unit("분")
                }
                timerRow(.untilTime, title: "특정 시각") {
                    MenuBarNumberField(
                        value: model.untilHour,
                        stepping: MenuBarModel.hourStepping,
                        digits: 2,
                        isZeroPadded: true,
                        accessibilityLabel: "시"
                    ) { model.setUntilHour($0) }
                    unit(":")
                    MenuBarNumberField(
                        value: model.untilMinute,
                        stepping: MenuBarModel.minuteStepping,
                        digits: 2,
                        isZeroPadded: true,
                        accessibilityLabel: "분"
                    ) { model.setUntilMinute($0) }
                    unit("까지")
                }
            }
        }
    }

    private func timerChip(_ choice: TimerChoice) -> some View {
        Button(model.title(for: choice)) {
            model.selectTimer(choice)
        }
        .buttonStyle(MenuBarControlButtonStyle(isSelected: model.selectedTimer == choice, fillsWidth: true))
    }

    /// A timer option that carries its own value: the title picks it, the fields change the value.
    private func timerRow<Fields: View>(
        _ choice: TimerChoice,
        title: String,
        @ViewBuilder fields: () -> Fields
    ) -> some View {
        let isSelected = model.selectedTimer == choice
        return HStack(spacing: MenuBarTheme.Spacing.xs) {
            Button {
                model.selectTimer(choice)
            } label: {
                Text(title)
                    .font(MenuBarTheme.Typography.label)
                    .foregroundStyle(isSelected ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.text)
                    .frame(maxWidth: .infinity, minHeight: MenuBarTheme.Size.controlHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MenuBarPressableButtonStyle())
            fields()
        }
        .padding(.horizontal, MenuBarTheme.Spacing.s)
        .menuBarSurface(isSelected: isSelected)
    }

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(MenuBarTheme.Typography.label)
            .foregroundStyle(MenuBarTheme.Palette.textSecondary)
    }

    // MARK: Rules

    private var rulesSection: some View {
        section("활성 규칙") {
            let rules = model.activeRules
            if rules.isEmpty {
                Text("활성 규칙 없음")
                    .font(MenuBarTheme.Typography.caption)
                    .foregroundStyle(MenuBarTheme.Palette.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.s) {
                    ForEach(rules.prefix(Self.visibleRuleLimit)) { rule in
                        RuleRow(rule: rule, isPaused: model.engine.isAutoPaused)
                    }
                    if rules.count > Self.visibleRuleLimit {
                        Text(verbatim: "외 \(rules.count - Self.visibleRuleLimit)개")
                            .font(MenuBarTheme.Typography.caption)
                            .foregroundStyle(MenuBarTheme.Palette.textSecondary)
                    }
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: MenuBarTheme.Spacing.xs) {
            Text("표시 방식")
                .font(MenuBarTheme.Typography.label)
                .foregroundStyle(MenuBarTheme.Palette.textSecondary)
            ForEach(MenuBarPresentation.allCases) { style in
                Button(style.title) {
                    presentation = style
                }
                .buttonStyle(MenuBarControlButtonStyle(isSelected: presentation == style))
            }
            Spacer(minLength: MenuBarTheme.Spacing.s)
            Group {
                OpenSettingsButton()
                Button("종료") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .buttonStyle(MenuBarControlButtonStyle())
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.s) {
            Text(title)
                .font(MenuBarTheme.Typography.sectionHeader)
                .foregroundStyle(MenuBarTheme.Palette.textSecondary)
            content()
        }
    }
}

private struct StatusHeader: View {
    let status: MenuBarStatus

    var body: some View {
        HStack(spacing: MenuBarTheme.Spacing.m) {
            Image(systemName: MenuBarIcon.symbolName(isAwake: status.isAwake))
                .font(MenuBarTheme.Typography.status)
                .foregroundStyle(status.isAwake ? MenuBarTheme.Palette.onAccent : MenuBarTheme.Palette.textSecondary)
                .frame(width: MenuBarTheme.Size.statusBadge, height: MenuBarTheme.Size.statusBadge)
                .background(
                    status.isAwake ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.fill,
                    in: RoundedRectangle(cornerRadius: MenuBarTheme.Radius.badge, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.xxs) {
                Text(status.line)
                    .font(MenuBarTheme.Typography.status)
                    .minimumScaleFactor(MenuBarTheme.Typography.statusMinimumScale)
                Text(status.detail)
                    .font(MenuBarTheme.Typography.caption)
                    .foregroundStyle(MenuBarTheme.Palette.textSecondary)
            }
            .lineLimit(1)
            .help(status.line)
        }
    }
}

private struct RuleRow: View {
    let rule: Rule
    /// Held back by the pause that follows turning everything off.
    let isPaused: Bool

    var body: some View {
        HStack(spacing: MenuBarTheme.Spacing.s) {
            Circle()
                .fill(isPaused ? MenuBarTheme.Palette.textTertiary : MenuBarTheme.Palette.accent)
                .frame(width: MenuBarTheme.Size.ruleDot, height: MenuBarTheme.Size.ruleDot)
            VStack(alignment: .leading, spacing: 0) {
                Text(rule.name)
                    .font(MenuBarTheme.Typography.label)
                Text(isPaused ? "일시 중지 · \(rule.conditionSummary)" : rule.conditionSummary)
                    .font(MenuBarTheme.Typography.caption)
                    .foregroundStyle(MenuBarTheme.Palette.textSecondary)
            }
            .lineLimit(1)
            Spacer(minLength: MenuBarTheme.Spacing.s)
            HStack(spacing: MenuBarTheme.Spacing.xs) {
                ForEach(KeepAwakeTarget.allCases.filter { rule.targets.contains($0) }, id: \.self) { target in
                    Image(systemName: target.symbolName)
                        .accessibilityLabel(target.title)
                }
            }
            .font(MenuBarTheme.Typography.caption)
            .foregroundStyle(MenuBarTheme.Palette.textSecondary)
        }
    }
}
