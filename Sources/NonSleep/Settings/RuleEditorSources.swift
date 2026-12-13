import AppKit
import NonSleepSystem
import UniformTypeIdentifiers

/// Where the rule editor gets its pickable apps and processes; tests pass fixed lists.
struct RuleEditorSources {
    var runningApps: @MainActor () -> [AppChoice]
    var runningProcesses: @MainActor () -> [RunningProcessList.Entry]
    var chooseApplication: @MainActor () -> URL?

    static var live: RuleEditorSources {
        RuleEditorSources(
            runningApps: liveRunningApps,
            runningProcesses: { RunningProcessList.current().sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } },
            chooseApplication: chooseApplicationWithPanel
        )
    }

    @MainActor
    private static func liveRunningApps() -> [AppChoice] {
        var seen: Set<String> = []
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> AppChoice? in
                guard let bundleID = app.bundleIdentifier, seen.insert(bundleID).inserted else { return nil }
                return AppChoice(bundleID: bundleID, displayName: app.localizedName ?? bundleID)
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    @MainActor
    private static func chooseApplicationWithPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = "선택"
        panel.message = "규칙에 사용할 앱을 고르세요."
        return panel.runModal() == .OK ? panel.url : nil
    }
}
