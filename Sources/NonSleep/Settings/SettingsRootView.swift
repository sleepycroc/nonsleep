import SwiftUI

enum SettingsTab: Hashable {
    case rules
    case safety
}

/// The settings window. Reads the engine from the environment: `.environmentObject(engine)`.
struct SettingsRootView: View {
    static let windowSize = CGSize(width: 560, height: 580)

    @EnvironmentObject var engine: AppEngine
    @State private var tab: SettingsTab
    private let sources: RuleEditorSources

    init(tab: SettingsTab = .rules, sources: RuleEditorSources = .live) {
        _tab = State(initialValue: tab)
        self.sources = sources
    }

    var body: some View {
        TabView(selection: $tab) {
            RulesSettingsView(sources: sources)
                .tabItem { Label("규칙", systemImage: "list.bullet.rectangle") }
                .tag(SettingsTab.rules)
            SafetySettingsView()
                .tabItem { Label("안전·일반", systemImage: "shield.lefthalf.filled") }
                .tag(SettingsTab.safety)
        }
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
    }
}
