import Foundation

extension WeeklySchedule {
    /// Whether `date` falls inside the schedule.
    ///
    /// The window starts on each selected weekday, start inclusive and end exclusive.
    /// A window that crosses midnight belongs to the weekday it starts on, so
    /// Friday 22:00-02:00 covers Saturday 01:00. Equal start and end means the whole day.
    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)

        if isAllDay {
            return weekdays.contains(weekday)
        }
        if crossesMidnight {
            return (weekdays.contains(weekday) && minute >= startMinute)
                || (weekdays.contains(Self.weekday(before: weekday)) && minute < endMinute)
        }
        return weekdays.contains(weekday) && startMinute <= minute && minute < endMinute
    }

    /// The first instant strictly after `date` at which `contains(_:calendar:)` changes value,
    /// or `nil` when it never changes (no weekdays, or every day all day).
    public func nextTransition(after date: Date, calendar: Calendar) -> Date? {
        guard !weekdays.isEmpty else { return nil }

        let today = calendar.startOfDay(for: date)
        var boundaries: [Date] = []
        // One day back catches an overnight window still open; eight ahead spans a full week.
        for offset in -1...8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  weekdays.contains(calendar.component(.weekday, from: day)),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day)
            else { continue }

            if isAllDay {
                boundaries += [day, nextDay]
            } else if let start = Self.instant(at: startMinute, on: day, calendar: calendar),
                      let end = Self.instant(at: endMinute, on: crossesMidnight ? nextDay : day, calendar: calendar) {
                boundaries += [start, end]
            }
        }

        // The state is constant between boundaries, so the first boundary whose state
        // differs from the current one is where it flips; adjacent windows are skipped.
        let current = contains(date, calendar: calendar)
        return boundaries
            .filter { $0 > date }
            .sorted()
            .first { contains($0, calendar: calendar) != current }
    }

    private static func weekday(before weekday: Int) -> Int {
        weekday == 1 ? 7 : weekday - 1
    }

    private static func instant(at minute: Int, on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
    }
}
