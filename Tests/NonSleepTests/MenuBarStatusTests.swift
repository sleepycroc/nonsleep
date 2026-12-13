import Foundation
import NonSleepCore
import Testing
@testable import NonSleep

@MainActor
@Suite struct MenuBarStatusTests {
    let harness = EngineHarness()

    private func status(of engine: AppEngine, calendar: Calendar = EngineHarness.calendar) -> MenuBarStatus {
        MenuBarStatus(engine: engine, calendar: calendar)
    }

    private func lowBattery() -> PowerSnapshot {
        PowerSnapshot(isOnBattery: true, batteryPercent: 12, thermal: .nominal)
    }

    @Test func offSaysWhatTurningOnWouldKeepAwake() {
        let shown = status(of: harness.startedEngine())

        #expect(!shown.isAwake)
        #expect(shown.line == "꺼짐")
        #expect(shown.detail == "켜면 화면, 시스템 잠자기를 방지합니다")
    }

    @Test func sessionWithoutATimerRunsUntilTurnedOff() throws {
        let engine = harness.startedEngine()
        try engine.manualOn(targets: [.disk, .display])

        let shown = status(of: engine)
        #expect(shown.isAwake)
        #expect(shown.line == "켜짐 · 직접 끌 때까지")
        #expect(shown.detail == "화면, 디스크 잠자기 방지 중")
    }

    @Test func timedSessionShowsItsEndTime() throws {
        let engine = harness.startedEngine()
        try engine.manualOn(timer: .until(hour: 15, minute: 30))

        #expect(status(of: engine).line == "켜짐 · 15:30까지")
    }

    @Test func endTimeIsReadInTheCalendarsTimeZone() throws {
        let engine = harness.startedEngine()
        try engine.manualOn(timer: .until(hour: 15, minute: 30))
        var seoul = EngineHarness.calendar
        seoul.timeZone = try #require(TimeZone(identifier: "Asia/Seoul"))

        #expect(status(of: engine, calendar: seoul).line == "켜짐 · 00:30까지")
    }

    @Test func activeRulesAreNamedInTheirStoredOrder() throws {
        let engine = try harness.menuBarModelWithActiveRules().engine

        let shown = status(of: engine)
        #expect(shown.line == "켜짐 · 업무 시간, Xcode 빌드")
        #expect(shown.detail == "시스템, 디스크 잠자기 방지 중")
    }

    @Test func rulesWhoseConditionDoesNotHoldAreLeftOut() throws {
        let rules = [try MenuBarFixture.officeHours(), MenuBarFixture.xcodeBuild()]
        let engine = harness.startedEngine(config: NonSleepConfig(rules: rules))

        #expect(status(of: engine).line == "켜짐 · 업무 시간")
    }

    @Test func sessionAndRulesAreBothNamed() throws {
        let engine = try harness.menuBarModelWithActiveRules().engine
        try engine.manualOn(targets: [.display], timer: .preset(.thirtyMinutes))

        #expect(status(of: engine).line == "켜짐 · 08:30까지 · 업무 시간, Xcode 빌드")
    }

    @Test func turningOffWhileRulesAreActiveNamesThePause() throws {
        let engine = try harness.menuBarModelWithActiveRules().engine
        engine.manualOff()

        let shown = status(of: engine)
        #expect(!shown.isAwake)
        #expect(shown.line == "꺼짐 · 규칙 일시 중지")
    }

    @Test func turningOffWithNoActiveRulesIsPlainOff() throws {
        let engine = harness.startedEngine()
        try engine.manualOn()
        engine.manualOff()
        #expect(engine.isAutoPaused)

        #expect(status(of: engine).line == "꺼짐")
    }

    @Test func lidModeHeldBackOnItsOwnReadsAsOffWithTheReason() throws {
        harness.power.current = lowBattery()
        let engine = harness.startedEngine()
        try engine.manualOn(targets: [.lidClosed])

        let shown = status(of: engine)
        #expect(!shown.isAwake)
        #expect(shown.line == "꺼짐 · 덮개 모드 일시 중단")
    }

    @Test func heldBackLidModeIsLeftOutOfWhatIsKeptAwake() throws {
        harness.power.current = lowBattery()
        let engine = harness.startedEngine()
        try engine.manualOn(targets: [.display, .lidClosed])

        let shown = status(of: engine)
        #expect(shown.line == "켜짐 · 직접 끌 때까지")
        #expect(shown.detail == "화면 잠자기 방지 중")
    }

    @Test func scheduleSummariesNameDaysAndHours() throws {
        let weekdays = try WeeklySchedule(weekdays: Set(2...6), startMinute: 9 * 60, endMinute: 17 * 60)
        let everyDay = try WeeklySchedule(weekdays: Set(1...7), startMinute: 0, endMinute: 0)
        let scattered = try WeeklySchedule(weekdays: [1, 2, 4], startMinute: 22 * 60, endMinute: 2 * 60)

        #expect(weekdays.summary == "평일 · 09:00–17:00")
        #expect(everyDay.summary == "매일 · 종일")
        #expect(scattered.summary == "월·수·일 · 22:00–02:00")
    }
}
