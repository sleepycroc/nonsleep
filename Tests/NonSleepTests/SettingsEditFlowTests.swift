import Foundation
import NonSleepCore
import Testing
@testable import NonSleep

@MainActor
@Suite struct SettingsEditFlowTests {
    let harness = EngineHarness()
    let store: ConfigStore
    let engine: AppEngine

    init() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("nonsleep-settings-\(UUID().uuidString)")
        store = ConfigStore(url: directory.appendingPathComponent("config.json"))
        engine = harness.makeEngine(configStore: store)
        engine.start()
    }

    static func officeDraft() -> RuleDraft {
        var draft = RuleDraft()
        draft.name = "근무 시간"
        draft.kind = .schedule
        draft.weekdays = Set(2...6)
        draft.targets = [.system]
        return draft
    }

    @Test func addingADraftWritesTheRuleToConfigJSON() throws {
        let rule = try Self.officeDraft().makeRule(id: UUID())

        engine.addRule(rule)

        #expect(try store.load().rules == [rule])
        let json = try String(contentsOf: store.url, encoding: .utf8)
        #expect(json.contains(rule.id.uuidString))
    }

    @Test func editingTogglingAndDeletingArePersisted() throws {
        let rule = try Self.officeDraft().makeRule(id: UUID())
        engine.addRule(rule)

        var draft = RuleDraft(rule: rule)
        draft.name = "야간 빌드"
        draft.targets = [.system, .disk]
        let edited = try draft.makeRule(id: rule.id)
        engine.updateRule(edited)
        #expect(try store.load().rules == [edited])

        engine.toggleRule(id: rule.id)
        #expect(try store.load().rules.first?.isEnabled == false)

        engine.deleteRule(id: rule.id)
        #expect(try store.load().rules.isEmpty)
    }

    @Test func safetySettingsArePersisted() throws {
        engine.setBatteryFloor(percent: 35)
        engine.setManualDefaultTargets([.display, .disk])

        let saved = try store.load()
        #expect(saved.batteryFloorPercent == 35)
        #expect(saved.manualDefaultTargets == [.display, .disk])
    }
}
