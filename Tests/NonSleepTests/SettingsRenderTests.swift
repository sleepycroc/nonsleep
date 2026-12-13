import AppKit
import Foundation
import NonSleepCore
import NonSleepSystem
import SwiftUI
import Testing
@testable import NonSleep

/// Renders the settings screens to PNGs for visual review.
/// ImageRenderer draws AppKit-backed controls as placeholders on macOS, so each screen is also
/// snapshotted from an offscreen window ("-window.png"), which shows the real controls.
@MainActor
@Suite struct SettingsRenderTests {
    static let directory: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nonsleep-settings-renders")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static let apps = [
        AppChoice(bundleID: "com.apple.FinalCut", displayName: "Final Cut Pro"),
        AppChoice(bundleID: "com.apple.Safari", displayName: "Safari"),
    ]

    static let processes = ["xcodebuild", "ffmpeg", "node", "python3", "swift-build"].enumerated().map { index, name in
        RunningProcessList.Entry(
            identity: ProcessIdentity(pid: Int32(4000 + index), startTime: Date(timeIntervalSince1970: 1_000)),
            name: name
        )
    }

    static let sources = RuleEditorSources(
        runningApps: { apps },
        runningProcesses: { processes },
        chooseApplication: { nil }
    )

    let harness = EngineHarness()

    func sampleEngine(helperInstalled: Bool = true) throws -> AppEngine {
        harness.lid.helperInstalled = helperInstalled
        let schedule = try WeeklySchedule(weekdays: Set(2...6), startMinute: 9 * 60, endMinute: 18 * 60)
        let night = try WeeklySchedule(weekdays: [1, 7], startMinute: 23 * 60, endMinute: 7 * 60)
        return harness.startedEngine(config: NonSleepConfig(rules: [
            Rule(name: "영상 편집", condition: .appRunning(bundleID: "com.apple.FinalCut", displayName: "Final Cut Pro"), targets: [.display, .system]),
            Rule(name: "근무 시간", condition: .schedule(schedule), targets: [.system, .disk]),
            Rule(name: "주말 밤 백업", isEnabled: false, condition: .schedule(night), targets: [.system, .lidClosed, .disk]),
        ]))
    }

    func render(_ view: some View, engine: AppEngine, named name: String, size: CGSize) throws {
        let content = view.environmentObject(engine).frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        #expect(image.width > 0 && image.height > 0)
        try write(NSBitmapImageRep(cgImage: image), to: "\(name).png")

        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        let host = NSHostingView(rootView: content)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.display()
        let snapshot = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: snapshot)
        #expect(snapshot.pixelsWide > 0 && snapshot.pixelsHigh > 0)
        try write(snapshot, to: "\(name)-window.png")
        window.close()
    }

    func write(_ bitmap: NSBitmapImageRep, to fileName: String) throws {
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        #expect(!data.isEmpty)
        let url = Self.directory.appendingPathComponent(fileName)
        try data.write(to: url)
        print("render: \(url.path)")
    }

    func editor(_ draft: RuleDraft) -> some View {
        RuleEditorView(title: "규칙 편집", ruleID: UUID(), draft: draft, sources: Self.sources) { _ in }
    }

    @Test func rulesTab() throws {
        try render(SettingsRootView(tab: .rules, sources: Self.sources), engine: sampleEngine(), named: "settings-rules", size: CGSize(width: 560, height: 480))
    }

    @Test func emptyRulesTab() throws {
        try render(SettingsRootView(tab: .rules, sources: Self.sources), engine: harness.startedEngine(), named: "settings-rules-empty", size: CGSize(width: 560, height: 480))
    }

    @Test func safetyTab() throws {
        try render(SettingsRootView(tab: .safety, sources: Self.sources), engine: sampleEngine(helperInstalled: false), named: "settings-safety", size: CGSize(width: 560, height: 480))
    }

    @Test func appEditor() throws {
        var draft = RuleDraft()
        draft.name = "영상 편집"
        draft.app = Self.apps[0]
        try render(editor(draft), engine: sampleEngine(), named: "editor-app", size: CGSize(width: 500, height: 680))
    }

    @Test func processEditor() throws {
        var draft = RuleDraft()
        draft.name = "빌드"
        draft.kind = .process
        draft.process = Self.processes[0]
        draft.targets = [.system]
        try render(editor(draft), engine: sampleEngine(), named: "editor-process", size: CGSize(width: 500, height: 680))
    }

    @Test func scheduleEditor() throws {
        var draft = RuleDraft()
        draft.name = "야간 백업"
        draft.kind = .schedule
        draft.startMinute = 23 * 60
        draft.endMinute = 6 * 60
        draft.targets = [.system, .disk]
        try render(editor(draft), engine: sampleEngine(), named: "editor-schedule", size: CGSize(width: 500, height: 680))
    }
}
