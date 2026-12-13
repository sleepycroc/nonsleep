import SwiftUI

/// The menu bar item itself: a sun while anything is kept awake, a sleeping moon otherwise.
struct MenuBarIcon: View {
    static func symbolName(isAwake: Bool) -> String {
        isAwake ? "sun.max.fill" : "moon.zzz"
    }

    @ObservedObject var engine: AppEngine

    var body: some View {
        let isAwake = !engine.targets.isEmpty
        Image(systemName: Self.symbolName(isAwake: isAwake))
            .accessibilityLabel(isAwake ? "NonSleep 켜짐" : "NonSleep 꺼짐")
    }
}
