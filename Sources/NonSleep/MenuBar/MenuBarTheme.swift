import SwiftUI

/// Design tokens for the menu bar UI. Views take every spacing, radius, size, font, and color from here,
/// so the popover stays on one grid and one palette.
enum MenuBarTheme {
    /// A 4-point grid with one half step.
    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
    }

    enum Radius {
        static let field: CGFloat = 4
        static let control: CGFloat = 6
        static let surface: CGFloat = 8
        static let badge: CGFloat = 10
    }

    enum Size {
        static let popoverWidth: CGFloat = 320
        static let statusBadge: CGFloat = 36
        static let primaryButtonHeight: CGFloat = 36
        static let controlHeight: CGFloat = 26
        static let numberFieldHeight: CGFloat = 20
        static let digitWidth: CGFloat = 8
        static let stepperColumn: CGFloat = 14
        static let symbolColumn: CGFloat = 18
        static let ruleDot: CGFloat = 6
        static let hairline: CGFloat = 1
    }

    enum Typography {
        static var status: Font { .title3.weight(.semibold) }
        static let statusMinimumScale: CGFloat = 0.85
        static var action: Font { .body.weight(.semibold) }
        static var label: Font { .callout }
        static var labelStrong: Font { .callout.weight(.medium) }
        static var caption: Font { .subheadline }
        static var sectionHeader: Font { .subheadline.weight(.semibold) }
        static var numeral: Font { .callout.monospacedDigit() }
        static var stepperSymbol: Font { .system(size: 7, weight: .bold) }
    }

    enum Palette {
        static var accent: Color { .accentColor }
        static var onAccent: Color { .white }
        static var warning: Color { .orange }
        static var danger: Color { .red }
        static var text: Color { .primary }
        static var textSecondary: Color { .secondary }
        static var textTertiary: Color { Color(nsColor: .tertiaryLabelColor) }
        /// Resting fill of neutral controls and surfaces.
        static var fill: Color { .primary.opacity(0.06) }
        /// Fill of the main button while it is not accent-filled.
        static var fillStrong: Color { .primary.opacity(0.1) }
        static var stroke: Color { .primary.opacity(0.14) }
        static var selectedFill: Color { .accentColor.opacity(0.14) }
        static var selectedStroke: Color { .accentColor.opacity(0.5) }
        static var field: Color { Color(nsColor: .textBackgroundColor) }
    }

    enum Opacity {
        static let pressed = 0.7
        static let disabled = 0.4
        static let bannerTint = 0.12
    }

    enum Motion {
        static var quick: Animation { .easeOut(duration: 0.12) }
    }
}
