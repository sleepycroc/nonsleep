import Foundation

enum Weekday {
    static let sunday = 1
    static let monday = 2
    static let friday = 6
    static let saturday = 7
}

let seoulCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return calendar
}()

func december(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    seoulCalendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
}
