import SwiftUI

@main
struct NonSleepApp: App {
    @AppStorage(MenuBarPresentation.storageKey) private var presentation = MenuBarPresentation.popover

    private let engine: AppEngine
    private let lifecycle: AppLifecycle
    private let model: MenuBarModel

    init() {
        let engine = AppEngine(dependencies: .live(environment: ProcessInfo.processInfo.environment))
        let lifecycle = AppLifecycle(engine: engine)
        lifecycle.start()
        self.engine = engine
        self.lifecycle = lifecycle
        model = MenuBarModel(engine: engine)
    }

    var body: some Scene {
        // Both presentations are declared and only the chosen one is inserted, so switching takes effect at once.
        MenuBarExtra(isInserted: isInserted(.popover)) {
            PopoverView(model: model, presentation: $presentation)
        } label: {
            MenuBarIcon(engine: engine)
        }
        .menuBarExtraStyle(.window)

        MenuBarExtra(isInserted: isInserted(.menu)) {
            ClassicMenuView(model: model, presentation: $presentation)
        } label: {
            MenuBarIcon(engine: engine)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsRootView()
                .environmentObject(engine)
        }
    }

    /// Insertion follows the stored style alone, so dragging the icon out of the menu bar is not remembered.
    private func isInserted(_ style: MenuBarPresentation) -> Binding<Bool> {
        Binding(get: { presentation == style }, set: { _ in })
    }
}
