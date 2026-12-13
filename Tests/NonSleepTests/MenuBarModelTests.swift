import Combine
import Foundation
import NonSleepCore
import Testing
@testable import NonSleep

@MainActor
@Suite struct MenuBarModelTests {
    let harness = EngineHarness()

    static func afterMinutes(_ minutes: Int) -> Date {
        EngineHarness.start.addingTimeInterval(TimeInterval(minutes * 60))
    }

    // MARK: Main switch

    @Test func turningOnStartsASessionWithTheDefaultTargets() {
        let model = harness.menuBarModel()

        model.togglePower()

        #expect(harness.assertions.held == [.display, .system])
        #expect(model.isOn)
        #expect(model.selectedTimer == .untilOff)
        #expect(model.isSelected(.display))
        #expect(!model.isSelected(.disk))
    }

    @Test func turningOffEndsTheSession() {
        let model = harness.menuBarModel()
        model.togglePower()

        model.togglePower()

        #expect(model.engine.manualSession == nil)
        #expect(harness.assertions.held.isEmpty)
        #expect(!model.isOn)
        #expect(model.selectedTimer == nil)
    }

    @Test func turningOffWhileOnlyRulesKeepItAwakePausesThem() throws {
        let model = try harness.menuBarModelWithActiveRules()
        #expect(model.isOn)

        model.togglePower()

        #expect(model.engine.isAutoPaused)
        #expect(harness.assertions.held.isEmpty)
        #expect(!model.isOn)
    }

    @Test func turningOnNeedsDefaultTargets() {
        let model = harness.menuBarModel(config: NonSleepConfig(manualDefaultTargets: []))

        #expect(!model.canTogglePower)
    }

    // MARK: Targets

    @Test func pickingATargetWhileOffStartsASessionWithOnlyThatTarget() {
        let model = harness.menuBarModel()

        model.setTarget(.disk, isSelected: true)

        #expect(model.engine.manualSession == ManualSession(targets: [.disk]))
    }

    @Test func targetsOfARunningSessionChangeWithoutMovingItsEndTime() {
        let model = harness.menuBarModel()
        model.selectTimer(.preset(.thirtyMinutes))

        model.setTarget(.disk, isSelected: true)
        model.setTarget(.display, isSelected: false)

        let expected = ManualSession(targets: [.system, .disk], endsAt: Self.afterMinutes(30))
        #expect(model.engine.manualSession == expected)
    }

    @Test func droppingTheLastTargetLeavesActiveRulesRunning() throws {
        let model = try harness.menuBarModelWithActiveRules()
        model.setTarget(.display, isSelected: true)
        #expect(harness.assertions.held == [.display, .system, .disk])

        model.setTarget(.display, isSelected: false)

        #expect(harness.assertions.held == [.system, .disk])
        #expect(!model.engine.isAutoPaused)
        #expect(model.selectedTimer == nil)
    }

    @Test func pickingATargetAfterTheSessionWasEmptiedStartsAFreshOne() {
        let model = harness.menuBarModel()
        model.selectTimer(.preset(.thirtyMinutes))
        model.setTarget(.display, isSelected: false)
        model.setTarget(.system, isSelected: false)
        #expect(!model.isOn)

        model.setTarget(.disk, isSelected: true)

        #expect(model.engine.manualSession == ManualSession(targets: [.disk]))
    }

    @Test func aPickedLidTargetCanStillBeDroppedWhileTheHelperIsMissing() {
        harness.lid.helperInstalled = false
        let stored = NonSleepConfig(manual: ManualSession(targets: [.display, .lidClosed]))
        let model = harness.menuBarModel(config: stored)
        #expect(model.canToggle(.lidClosed))

        model.setTarget(.lidClosed, isSelected: false)

        #expect(model.engine.manualSession == ManualSession(targets: [.display]))
        #expect(!model.canToggle(.lidClosed))
    }

    // MARK: Timer

    @Test func pickingATimerWhileOffStartsATimedSessionWithTheDefaults() {
        let model = harness.menuBarModel()

        model.selectTimer(.preset(.thirtyMinutes))

        let expected = ManualSession(targets: [.display, .system], endsAt: Self.afterMinutes(30))
        #expect(model.engine.manualSession == expected)
        #expect(model.selectedTimer == .preset(.thirtyMinutes))
    }

    @Test func pickingATimerWhileOnMovesTheEndTimeAndKeepsTheTargets() {
        let model = harness.menuBarModel()
        model.setTarget(.disk, isSelected: true)

        model.selectTimer(.preset(.oneHour))
        #expect(model.engine.manualSession == ManualSession(targets: [.disk], endsAt: Self.afterMinutes(60)))

        model.selectTimer(.untilOff)
        #expect(model.engine.manualSession == ManualSession(targets: [.disk]))
        #expect(model.selectedTimer == .untilOff)
    }

    @Test func anEndTimeThatWasNotPickedHereHighlightsNoTimer() throws {
        let model = harness.menuBarModel()

        try model.engine.manualOn(timer: .preset(.oneHour))

        #expect(model.selectedTimer == nil)
    }

    @Test func customMinutesAreClampedAndRetimeTheRunningCustomTimer() {
        let model = harness.menuBarModel()
        model.selectTimer(.customMinutes)
        #expect(model.engine.manualSession?.endsAt == Self.afterMinutes(model.customMinutes))

        model.setCustomMinutes(5_000)

        #expect(model.customMinutes == 1_440)
        #expect(model.engine.manualSession?.endsAt == Self.afterMinutes(1_440))
        #expect(model.selectedTimer == .customMinutes)
    }

    @Test func changingCustomMinutesLeavesAnotherRunningTimerAlone() {
        let model = harness.menuBarModel()
        model.selectTimer(.preset(.thirtyMinutes))

        model.setCustomMinutes(90)

        #expect(model.customMinutes == 90)
        #expect(model.engine.manualSession?.endsAt == Self.afterMinutes(30))
        #expect(model.selectedTimer == .preset(.thirtyMinutes))
    }

    @Test func untilTimeUsesTheHourAndMinuteFields() {
        let model = harness.menuBarModel()
        model.setUntilHour(15)
        model.setUntilMinute(30)

        model.selectTimer(.untilTime)

        #expect(model.engine.manualSession?.endsAt == Self.afterMinutes(7 * 60 + 30))
        #expect(model.selectedTimer == .untilTime)
    }

    @Test func clockFieldsWrapAndSnapToTheirStep() {
        let minutes = MenuBarModel.minuteStepping
        #expect(minutes.next(after: 55) == 0)
        #expect(minutes.next(after: 7) == 10)
        #expect(minutes.previous(before: 0) == 55)
        #expect(minutes.previous(before: 7) == 5)

        let hours = MenuBarModel.hourStepping
        #expect(hours.next(after: 23) == 0)
        #expect(hours.previous(before: 0) == 23)
    }

    @Test func customMinutesStopAtTheEndsOfTheirRange() {
        let stepping = MenuBarModel.customMinutesStepping

        #expect(stepping.next(after: 1) == 5)
        #expect(stepping.next(after: 1_440) == 1_440)
        #expect(stepping.previous(before: 47) == 45)
        #expect(stepping.previous(before: 5) == 1)
    }

    // MARK: Engine

    @Test func engineChangesAreRepublishedForObservingViews() {
        let model = harness.menuBarModel()
        var changes = 0
        let subscription = model.objectWillChange.sink { changes += 1 }
        defer { subscription.cancel() }

        harness.apps.emit(["com.any"])

        #expect(changes > 0)
    }

    @Test func engineRefreshEndsASessionThatRanOutWhileNoWakeFired() {
        let model = harness.menuBarModel()
        model.selectTimer(.preset(.thirtyMinutes))

        harness.clock.now = Self.afterMinutes(30)
        model.engine.refresh()

        #expect(model.engine.manualSession == nil)
        #expect(harness.assertions.held.isEmpty)
    }

    @Test func installingTheHelperUnlocksLidMode() async {
        harness.lid.helperInstalled = false
        let model = harness.menuBarModel()
        #expect(model.needsHelper(for: .lidClosed))

        await model.installLidHelper()

        #expect(!model.needsHelper(for: .lidClosed))
        #expect(!model.isInstallingHelper)
    }

    @Test func engineErrorsSurfaceAsADismissibleProblem() {
        harness.lid.enableError = FakeFailure()
        let model = harness.menuBarModel()

        model.setTarget(.lidClosed, isSelected: true)
        #expect(model.problem?.detail == String(describing: FakeFailure()))

        model.dismissProblem()
        #expect(model.problem == nil)
    }

    @Test func storedStyleValuesStayStable() {
        #expect(MenuBarPresentation.storageKey == "menuStyle")
        #expect(MenuBarPresentation.allCases.map(\.rawValue) == ["popover", "menu"])
    }
}
