import Foundation
import Testing
@testable import NonSleepCore

@Suite struct ConfigStoreTests {
    private let directory: URL
    private let store: ConfigStore

    init() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigStoreTests-\(UUID().uuidString)", isDirectory: true)
        store = ConfigStore(url: directory.appendingPathComponent("nested/config.json"))
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func missingFileLoadsDefaults() throws {
        defer { cleanUp() }
        #expect(try store.load() == NonSleepConfig())
    }

    @Test func saveThenLoadKeepsEveryFieldIncludingSubSecondStartTimes() throws {
        defer { cleanUp() }
        let startTime = Date(timeIntervalSince1970: 1_797_183_465.987654)
        let ruleID = UUID()
        let config = NonSleepConfig(
            rules: [
                Rule(
                    id: ruleID,
                    name: "backup",
                    condition: .processRunning(process: ProcessIdentity(pid: 321, startTime: startTime), name: "rsync"),
                    targets: [.system, .disk]
                ),
                Rule(name: "night", isEnabled: false, condition: .schedule(try WeeklySchedule(weekdays: [1, 7], startMinute: 1380, endMinute: 360)), targets: [.lidClosed]),
            ],
            manual: ManualSession(targets: [.display], endsAt: Date(timeIntervalSince1970: 1_797_190_000.5)),
            autoPause: AutoPause(pausedRuleIDs: [ruleID]),
            manualDefaultTargets: [.display],
            batteryFloorPercent: 35
        )

        try store.save(config)
        let loaded = try store.load()

        #expect(loaded == config)
        guard case .processRunning(let process, _) = loaded.rules[0].condition else {
            Issue.record("expected a process rule")
            return
        }
        #expect(process.startTime == startTime)
    }

    @Test func corruptedFileThrowsCorrupted() throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: store.url)
        #expect {
            try store.load()
        } throws: { error in
            if case ConfigStoreError.corrupted = error { return true }
            return false
        }
    }

    @Test func futureSchemaVersionIsRejected() throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"schemaVersion": 99}"#.utf8).write(to: store.url)
        #expect(throws: ConfigStoreError.unsupportedSchemaVersion(99)) {
            try store.load()
        }
    }
}
