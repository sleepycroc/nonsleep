import NonSleepCore
import NonSleepSystem
import SwiftUI

@main
struct PlaceholderApp: App {
    var body: some Scene {
        MenuBarExtra("NonSleep", systemImage: "moon.zzz") {
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}
