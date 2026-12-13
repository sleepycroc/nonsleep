import Foundation
import Testing
@testable import NonSleepCore

@Suite("WeeklySchedule matching")
struct MatchingScheduleTests {
    let weekdaysNineToSix = try! WeeklySchedule(weekdays: Set(2...6), startMinute: 9 * 60, endMinute: 18 * 60)
    let fridayNight = try! WeeklySchedule(weekdays: [Weekday.friday], startMinute: 22 * 60, endMinute: 2 * 60)

    @Test func fixtureCalendarStartsOnFriday() {
        #expect(seoulCalendar.component(.weekday, from: december(4, 12, 0)) == Weekday.friday)
    }

    @Test func daytimeWindowIncludesStartAndExcludesEnd() {
        let schedule = weekdaysNineToSix
        #expect(!schedule.contains(december(4, 8, 59, 59), calendar: seoulCalendar))
        #expect(schedule.contains(december(4, 9, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(4, 17, 59, 59), calendar: seoulCalendar))
        #expect(!schedule.contains(december(4, 18, 0), calendar: seoulCalendar))
    }

    @Test func daytimeWindowSkipsUnselectedWeekdays() {
        #expect(!weekdaysNineToSix.contains(december(5, 10, 0), calendar: seoulCalendar))
        #expect(!weekdaysNineToSix.contains(december(6, 10, 0), calendar: seoulCalendar))
        #expect(weekdaysNineToSix.contains(december(7, 10, 0), calendar: seoulCalendar))
    }

    @Test func overnightWindowBelongsToStartWeekday() {
        let schedule = fridayNight
        #expect(!schedule.contains(december(4, 21, 59), calendar: seoulCalendar))
        #expect(schedule.contains(december(4, 22, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(4, 23, 59, 59), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 0, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 1, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 1, 59, 59), calendar: seoulCalendar))
        #expect(!schedule.contains(december(5, 2, 0), calendar: seoulCalendar))
        #expect(!schedule.contains(december(5, 22, 30), calendar: seoulCalendar))
        #expect(!schedule.contains(december(4, 1, 0), calendar: seoulCalendar), "Thursday night is not selected")
    }

    @Test func overnightWindowWrapsFromSaturdayToSunday() throws {
        let schedule = try WeeklySchedule(weekdays: [Weekday.saturday], startMinute: 23 * 60, endMinute: 60)
        #expect(schedule.contains(december(5, 23, 30), calendar: seoulCalendar))
        #expect(schedule.contains(december(6, 0, 30), calendar: seoulCalendar))
        #expect(!schedule.contains(december(6, 1, 0), calendar: seoulCalendar))
        #expect(!schedule.contains(december(7, 0, 30), calendar: seoulCalendar))
    }

    @Test(arguments: [0, 600])
    func equalStartAndEndCoversTheWholeDay(minute: Int) throws {
        let schedule = try WeeklySchedule(weekdays: [Weekday.saturday], startMinute: minute, endMinute: minute)
        #expect(schedule.isAllDay)
        #expect(!schedule.contains(december(4, 23, 59, 59), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 0, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 12, 0), calendar: seoulCalendar))
        #expect(schedule.contains(december(5, 23, 59, 59), calendar: seoulCalendar))
        #expect(!schedule.contains(december(6, 0, 0), calendar: seoulCalendar))
    }

    @Test func nextTransitionOfDaytimeWindow() {
        let schedule = weekdaysNineToSix
        #expect(schedule.nextTransition(after: december(4, 8, 0), calendar: seoulCalendar) == december(4, 9, 0))
        #expect(schedule.nextTransition(after: december(4, 9, 0), calendar: seoulCalendar) == december(4, 18, 0))
        #expect(schedule.nextTransition(after: december(4, 12, 0), calendar: seoulCalendar) == december(4, 18, 0))
        #expect(schedule.nextTransition(after: december(4, 18, 0), calendar: seoulCalendar) == december(7, 9, 0))
    }

    @Test func nextTransitionOfOvernightWindow() {
        let schedule = fridayNight
        #expect(schedule.nextTransition(after: december(4, 12, 0), calendar: seoulCalendar) == december(4, 22, 0))
        #expect(schedule.nextTransition(after: december(4, 23, 0), calendar: seoulCalendar) == december(5, 2, 0))
        #expect(schedule.nextTransition(after: december(5, 1, 30), calendar: seoulCalendar) == december(5, 2, 0))
        #expect(schedule.nextTransition(after: december(5, 2, 0), calendar: seoulCalendar) == december(11, 22, 0))
    }

    @Test func nextTransitionSkipsBoundaryBetweenAdjacentAllDayWindows() throws {
        let weekend = try WeeklySchedule(weekdays: [Weekday.saturday, Weekday.sunday], startMinute: 0, endMinute: 0)
        #expect(weekend.nextTransition(after: december(5, 10, 0), calendar: seoulCalendar) == december(7, 0, 0))
        #expect(weekend.nextTransition(after: december(7, 0, 0), calendar: seoulCalendar) == december(12, 0, 0))
    }

    @Test func nextTransitionIsNilWhenStateNeverChanges() throws {
        let empty = try WeeklySchedule(weekdays: [], startMinute: 9 * 60, endMinute: 18 * 60)
        let always = try WeeklySchedule(weekdays: Set(1...7), startMinute: 0, endMinute: 0)
        #expect(empty.nextTransition(after: december(4, 12, 0), calendar: seoulCalendar) == nil)
        #expect(always.nextTransition(after: december(4, 12, 0), calendar: seoulCalendar) == nil)
    }

    @Test func nextTransitionIsTheFirstFlip() throws {
        let start = december(4, 12, 34, 56)
        let transition = try #require(fridayNight.nextTransition(after: start, calendar: seoulCalendar))
        let before = fridayNight.contains(start, calendar: seoulCalendar)
        #expect(fridayNight.contains(transition.addingTimeInterval(-1), calendar: seoulCalendar) == before)
        #expect(fridayNight.contains(transition, calendar: seoulCalendar) != before)
    }
}
