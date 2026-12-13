import AppKit
import NonSleepCore
import SwiftUI
import Testing
@testable import NonSleep

enum MenuBarFixture {
    static let xcodeBundleID = "com.apple.dt.Xcode"

    /// Active at the harness start time, Monday 08:00 UTC.
    static func officeHours() throws -> Rule {
        let schedule = try WeeklySchedule(weekdays: Set(2...6), startMinute: 8 * 60, endMinute: 18 * 60)
        return Rule(name: "업무 시간", condition: .schedule(schedule), targets: [.system])
    }

    /// Active while `xcodeBundleID` is among the running apps.
    static func xcodeBuild() -> Rule {
        Rule(
            name: "Xcode 빌드",
            condition: .appRunning(bundleID: xcodeBundleID, displayName: "Xcode"),
            targets: [.system, .disk]
        )
    }
}

extension EngineHarness {
    func menuBarModel(config: NonSleepConfig? = nil) -> MenuBarModel {
        MenuBarModel(engine: startedEngine(config: config), calendar: Self.calendar)
    }

    /// Both fixture rules are active, keeping the system and the disk awake with no manual session.
    func menuBarModelWithActiveRules() throws -> MenuBarModel {
        apps.current = [MenuBarFixture.xcodeBundleID]
        return menuBarModel(config: NonSleepConfig(rules: [try MenuBarFixture.officeHours(), MenuBarFixture.xcodeBuild()]))
    }
}

@MainActor
enum MenuBarRender {
    struct Output {
        let url: URL
        let pixelWidth: Int
        let pixelHeight: Int
    }

    /// A fixed place, so each run replaces the last one's images instead of piling up new folders.
    static let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("NonSleepMenuBarRenders", isDirectory: true)

    /// Draws `view` on a window-colored backdrop, writes `<name>.png`, and prints where it went.
    static func png(of view: some View, named name: String, colorScheme: ColorScheme = .light) throws -> Output {
        let renderer = ImageRenderer(
            content: view
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(name).png")
        try data.write(to: url, options: .atomic)
        print("MenuBar render \(name): \(url.path)")
        return Output(url: url, pixelWidth: image.width, pixelHeight: image.height)
    }
}
