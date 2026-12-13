import AppKit
import SwiftUI

/// Opens the Settings scene. The app has no Dock icon, so it steps forward first; otherwise the window
/// would open behind whatever is frontmost.
struct OpenSettingsButton: View {
    static let title = "설정…"

    var body: some View {
        if #available(macOS 14.0, *) {
            EnvironmentOpenSettingsButton()
        } else {
            Button(Self.title) {
                NSApplication.shared.activate(ignoringOtherApps: true)
                // macOS 13 has no public way to open the scene; this is the Settings menu command's action.
                NSApplication.shared.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }
        }
    }
}

@available(macOS 14.0, *)
private struct EnvironmentOpenSettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(OpenSettingsButton.title) {
            NSApplication.shared.activate(ignoringOtherApps: true)
            openSettings()
        }
    }
}
