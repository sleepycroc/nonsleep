import Foundation
import Testing
@testable import NonSleepCore

@Suite("ManualTimer")
struct MatchingManualTimerTests {
    let now = december(4, 10, 15, 30)

    @Test(arguments: zip(ManualTimer.Preset.allCases, [30, 60, 120, 240]))
    func presetAddsItsDuration(preset: ManualTimer.Preset, minutes: Int) throws {
        let end = try ManualTimer.preset(preset).endsAt(from: now, calendar: seoulCalendar)
        #expect(end == now.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    @Test(arguments: [1, 90, 1440])
    func customMinutesWithinRange(minutes: Int) throws {
        let end = try ManualTimer.customMinutes(minutes).endsAt(from: now, calendar: seoulCalendar)
        #expect(end == now.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    @Test(arguments: [-5, 0, 1441])
    func customMinutesOutOfRangeThrow(minutes: Int) {
        #expect(throws: ManualTimer.ValidationError.minutesOutOfRange(minutes)) {
            try ManualTimer.customMinutes(minutes).endsAt(from: now, calendar: seoulCalendar)
        }
    }

    @Test func untilLaterClockTimeEndsToday() throws {
        let end = try ManualTimer.until(hour: 23, minute: 30).endsAt(from: now, calendar: seoulCalendar)
        #expect(end == december(4, 23, 30))
    }

    @Test func untilPastClockTimeEndsTomorrow() throws {
        let end = try ManualTimer.until(hour: 8, minute: 0).endsAt(from: now, calendar: seoulCalendar)
        #expect(end == december(5, 8, 0))
    }

    @Test func untilCurrentMinuteEndsTomorrow() throws {
        let exact = december(4, 10, 15)
        let end = try ManualTimer.until(hour: 10, minute: 15).endsAt(from: exact, calendar: seoulCalendar)
        #expect(end == december(5, 10, 15))
    }

    @Test func untilRollsOverMonthAndYear() throws {
        let end = try ManualTimer.until(hour: 1, minute: 0).endsAt(from: december(31, 23, 0), calendar: seoulCalendar)
        let expected = seoulCalendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 1, minute: 0))
        #expect(end == expected)
    }

    @Test(arguments: [(24, 0), (-1, 0), (10, 60), (10, -1)])
    func untilInvalidClockTimeThrows(hour: Int, minute: Int) {
        #expect(throws: ManualTimer.ValidationError.clockTimeOutOfRange(hour: hour, minute: minute)) {
            try ManualTimer.until(hour: hour, minute: minute).endsAt(from: now, calendar: seoulCalendar)
        }
    }

    @Test func sessionExpiresExactlyAtComputedEnd() throws {
        let end = try ManualTimer.preset(.thirtyMinutes).endsAt(from: now, calendar: seoulCalendar)
        let session = ManualSession(targets: [.display], endsAt: end)
        #expect(!session.isExpired(at: end.addingTimeInterval(-1)))
        #expect(session.isExpired(at: end))
    }
}
