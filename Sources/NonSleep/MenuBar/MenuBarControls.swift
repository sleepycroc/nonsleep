import SwiftUI

// The popover draws its own controls in SwiftUI: AppKit-backed ones (text fields, switches, pickers) come
// out of ImageRenderer as placeholders, and the render tests are how this UI is checked without a screen.

// MARK: Surfaces

extension View {
    /// The shared look of a selectable control: a quiet fill at rest, the accent tint and outline when selected.
    func menuBarSurface(isSelected: Bool = false, radius: CGFloat = MenuBarTheme.Radius.control) -> some View {
        modifier(MenuBarSurface(isSelected: isSelected, radius: radius))
    }
}

private struct MenuBarSurface: ViewModifier {
    let isSelected: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(isSelected ? MenuBarTheme.Palette.selectedFill : MenuBarTheme.Palette.fill, in: shape)
            .overlay(
                shape.strokeBorder(
                    isSelected ? MenuBarTheme.Palette.selectedStroke : Color.clear,
                    lineWidth: MenuBarTheme.Size.hairline
                )
            )
            .animation(MenuBarTheme.Motion.quick, value: isSelected)
    }
}

/// Custom-drawn controls get no disabled look for free.
private struct MenuBarDisabledDimming: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.opacity(isEnabled ? 1 : MenuBarTheme.Opacity.disabled)
    }
}

// MARK: Buttons

/// Dims its label while pressed and draws nothing of its own.
struct MenuBarPressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? MenuBarTheme.Opacity.pressed : 1)
    }
}

struct MenuBarPrimaryButtonStyle: ButtonStyle {
    /// Accent-filled for turning on; the calmer fill is for turning off.
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MenuBarTheme.Typography.action)
            .foregroundStyle(isProminent ? MenuBarTheme.Palette.onAccent : MenuBarTheme.Palette.text)
            .frame(maxWidth: .infinity, minHeight: MenuBarTheme.Size.primaryButtonHeight)
            .background(
                isProminent ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.fillStrong,
                in: RoundedRectangle(cornerRadius: MenuBarTheme.Radius.surface, style: .continuous)
            )
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? MenuBarTheme.Opacity.pressed : 1)
            .modifier(MenuBarDisabledDimming())
    }
}

/// Chips, segments, and the small footer buttons.
struct MenuBarControlButtonStyle: ButtonStyle {
    var isSelected = false
    /// Stretches to share its row evenly instead of hugging the title.
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(MenuBarTheme.Typography.label)
            .foregroundStyle(isSelected ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.text)
            .lineLimit(1)
            .padding(.horizontal, MenuBarTheme.Spacing.s)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: MenuBarTheme.Size.controlHeight)
            .menuBarSurface(isSelected: isSelected)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? MenuBarTheme.Opacity.pressed : 1)
            .modifier(MenuBarDisabledDimming())
    }
}

// MARK: Target tile

/// A target as a tile: symbol, title, and a check mark, over a line saying what picking it does.
struct MenuBarTileToggleStyle: ToggleStyle {
    let symbolName: String
    /// Lights the symbol: the target is being kept awake right now, whoever asked for it.
    let isAwake: Bool
    let caption: String
    var captionColor = MenuBarTheme.Palette.textSecondary

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.xxs) {
                HStack(spacing: MenuBarTheme.Spacing.xs) {
                    Image(systemName: symbolName)
                        .foregroundStyle(isAwake ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.textSecondary)
                        .frame(width: MenuBarTheme.Size.symbolColumn)
                    configuration.label
                        .font(MenuBarTheme.Typography.labelStrong)
                    Spacer(minLength: 0)
                    Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(configuration.isOn ? MenuBarTheme.Palette.accent : MenuBarTheme.Palette.textTertiary)
                }
                Text(caption)
                    .font(MenuBarTheme.Typography.caption)
                    .foregroundStyle(captionColor)
            }
            .lineLimit(1)
            .padding(MenuBarTheme.Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .menuBarSurface(isSelected: configuration.isOn, radius: MenuBarTheme.Radius.surface)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuBarPressableButtonStyle())
        .modifier(MenuBarDisabledDimming())
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

// MARK: Number field

/// A small number with stepper arrows. Clicking the number turns it into a text field: Return or
/// clicking away commits what was typed, Escape drops it.
struct MenuBarNumberField: View {
    let value: Int
    let stepping: NumberStepping
    /// Digit slots to reserve, so the field keeps its width as the value changes.
    let digits: Int
    var isZeroPadded = false
    let accessibilityLabel: String
    let onChange: (Int) -> Void

    /// The text being typed; `nil` while the field only shows its value.
    @State private var draft: String?
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 0) {
            number
                .font(MenuBarTheme.Typography.numeral)
                .frame(width: CGFloat(digits) * MenuBarTheme.Size.digitWidth)
                .padding(.leading, MenuBarTheme.Spacing.xs)
            VStack(spacing: 0) {
                arrow("chevron.up", to: stepping.next(after: value))
                arrow("chevron.down", to: stepping.previous(before: value))
            }
            .frame(width: MenuBarTheme.Size.stepperColumn)
        }
        .frame(height: MenuBarTheme.Size.numberFieldHeight)
        .background(MenuBarTheme.Palette.field, in: shape)
        .overlay(shape.strokeBorder(MenuBarTheme.Palette.stroke, lineWidth: MenuBarTheme.Size.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(text)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(stepping.next(after: value))
            case .decrement: onChange(stepping.previous(before: value))
            @unknown default: break
            }
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: MenuBarTheme.Radius.field, style: .continuous)
    }

    private var text: String {
        isZeroPadded ? String(format: "%0*d", digits, value) : String(value)
    }

    @ViewBuilder private var number: some View {
        if draft != nil {
            TextField("", text: Binding(get: { draft ?? "" }, set: { draft = $0 }))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .focused($isTyping)
                .onSubmit { commit() }
                .onExitCommand { draft = nil }
                .onChange(of: isTyping) { typing in
                    if !typing {
                        commit()
                    }
                }
                .onAppear { isTyping = true }
        } else {
            Text(text)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
                .onTapGesture { draft = String(value) }
        }
    }

    private func arrow(_ symbolName: String, to stepped: Int) -> some View {
        Button {
            // An arrow steps from the value on show, so anything half typed is dropped.
            draft = nil
            onChange(stepped)
        } label: {
            Image(systemName: symbolName)
                .font(MenuBarTheme.Typography.stepperSymbol)
                .foregroundStyle(MenuBarTheme.Palette.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(MenuBarPressableButtonStyle())
    }

    private func commit() {
        guard let typed = draft else { return }
        draft = nil
        if let number = Int(typed.trimmingCharacters(in: .whitespaces)) {
            onChange(stepping.clamp(number))
        }
    }
}

// MARK: Banner

/// A notice above the main switch: why something is held back, or what went wrong.
struct MenuBarBanner: View {
    enum Kind {
        case warning
        case error
    }

    let kind: Kind
    let title: String
    let message: String?
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: MenuBarTheme.Spacing.s) {
            Image(systemName: kind == .warning ? "exclamationmark.triangle.fill" : "xmark.octagon.fill")
                .foregroundStyle(tint)
                .frame(width: MenuBarTheme.Size.symbolColumn)
            VStack(alignment: .leading, spacing: MenuBarTheme.Spacing.xxs) {
                Text(title)
                    .font(MenuBarTheme.Typography.labelStrong)
                if let message {
                    Text(message)
                        .font(MenuBarTheme.Typography.caption)
                        .foregroundStyle(MenuBarTheme.Palette.textSecondary)
                        .lineLimit(3)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let onDismiss {
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(MenuBarTheme.Typography.caption.weight(.semibold))
                        .foregroundStyle(MenuBarTheme.Palette.textSecondary)
                        .frame(width: MenuBarTheme.Size.symbolColumn, height: MenuBarTheme.Size.symbolColumn)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MenuBarPressableButtonStyle())
                .help("닫기")
                .accessibilityLabel("닫기")
            }
        }
        .padding(MenuBarTheme.Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            tint.opacity(MenuBarTheme.Opacity.bannerTint),
            in: RoundedRectangle(cornerRadius: MenuBarTheme.Radius.surface, style: .continuous)
        )
    }

    private var tint: Color {
        kind == .warning ? MenuBarTheme.Palette.warning : MenuBarTheme.Palette.danger
    }
}
