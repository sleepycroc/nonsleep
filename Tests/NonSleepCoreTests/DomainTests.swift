import Foundation
import Testing
@testable import NonSleepCore

@Suite struct DomainTests {
    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    @Test func rulesRoundTripForEveryConditionKind() throws {
        let conditions: [RuleCondition] = [
            .appRunning(bundleID: "us.zoom.xos", displayName: "zoom.us"),
            .processRunning(process: ProcessIdentity(pid: 4242, startTime: Date(timeIntervalSince1970: 1_797_000_000.123456)), name: "rsync"),
            .schedule(try WeeklySchedule(weekdays: [2, 3, 4, 5, 6], startMinute: 9 * 60, endMinute: 18 * 60)),
        ]
        for condition in conditions {
            let rule = Rule(name: "r", condition: condition, targets: [.display, .disk])
            #expect(try roundTrip(rule) == rule)
        }
    }

    @Test func scheduleRejectsOutOfRangeValues() {
        #expect(throws: WeeklySchedule.ValidationError.weekdayOutOfRange(8)) {
            try WeeklySchedule(weekdays: [1, 8], startMinute: 0, endMinute: 60)
        }
        #expect(throws: WeeklySchedule.ValidationError.minuteOutOfRange(1440)) {
            try WeeklySchedule(weekdays: [1], startMinute: 0, endMinute: 1440)
        }
        #expect(throws: WeeklySchedule.ValidationError.minuteOutOfRange(-1)) {
            try WeeklySchedule(weekdays: [1], startMinute: -1, endMinute: 60)
        }
    }

    @Test func decodingAnInvalidScheduleFails() {
        let json = Data(#"{"weekdays":[0],"startMinute":0,"endMinute":60}"#.utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(WeeklySchedule.self, from: json)
        }
    }

    @Test func scheduleShape() throws {
        #expect(try WeeklySchedule(weekdays: [1], startMinute: 600, endMinute: 600).isAllDay)
        #expect(try WeeklySchedule(weekdays: [6], startMinute: 22 * 60, endMinute: 2 * 60).crossesMidnight)
        #expect(try !WeeklySchedule(weekdays: [6], startMinute: 9 * 60, endMinute: 18 * 60).crossesMidnight)
    }

    @Test func manualSessionExpiry() {
        let end = Date(timeIntervalSince1970: 1_000)
        let timed = ManualSession(targets: [.display], endsAt: end)
        #expect(!timed.isExpired(at: end.addingTimeInterval(-0.001)))
        #expect(timed.isExpired(at: end))
        #expect(timed.isExpired(at: end.addingTimeInterval(1)))
        #expect(!ManualSession(targets: [.display]).isExpired(at: .distantFuture))
    }

    @Test func defaultConfig() {
        let config = NonSleepConfig()
        #expect(config.schemaVersion == NonSleepConfig.currentSchemaVersion)
        #expect(config.rules.isEmpty)
        #expect(config.manual == nil)
        #expect(config.autoPause == nil)
        #expect(config.manualDefaultTargets == [.display, .system])
        #expect(config.batteryFloorPercent == 20)
    }

    @Test func thermalLevelsCompareBySeverity() {
        #expect(ThermalLevel.nominal < .fair)
        #expect(ThermalLevel.fair < .serious)
        #expect(ThermalLevel.serious < .critical)
        #expect(!(ThermalLevel.critical < .serious))
        #expect(ThermalLevel.critical >= .serious)
    }

    @Test func powerAndSessionValuesRoundTrip() throws {
        let snapshots = [
            PowerSnapshot(isOnBattery: true, batteryPercent: 42, thermal: .serious),
            PowerSnapshot(isOnBattery: false, batteryPercent: nil, thermal: .critical),
        ]
        for snapshot in snapshots {
            #expect(try roundTrip(snapshot) == snapshot)
        }
        for level in ThermalLevel.allCases {
            #expect(try roundTrip(level) == level)
        }
        let untilOff = ManualSession(targets: [.display], endsAt: nil)
        #expect(try roundTrip(untilOff) == untilOff)
        let pause = AutoPause(pausedRuleIDs: [UUID(), UUID()])
        #expect(try roundTrip(pause) == pause)
    }
}
