import Foundation

public enum ManualTimer: Hashable, Sendable {
    case preset(Preset)
    case customMinutes(Int)
    case until(hour: Int, minute: Int)

    public enum Preset: Int, CaseIterable, Hashable, Sendable {
        case thirtyMinutes = 30
        case oneHour = 60
        case twoHours = 120
        case fourHours = 240

        public var minutes: Int { rawValue }
    }

    public enum ValidationError: Error, Equatable {
        case minutesOutOfRange(Int)
        case clockTimeOutOfRange(hour: Int, minute: Int)
    }

    public static let validCustomMinutes = 1...1440

    /// A clock time resolves to today, or to tomorrow when today's occurrence is not after `now`.
    public func endsAt(from now: Date, calendar: Calendar) throws(ValidationError) -> Date {
        switch self {
        case let .preset(preset):
            return now.addingTimeInterval(TimeInterval(preset.minutes * 60))
        case let .customMinutes(minutes):
            guard Self.validCustomMinutes.contains(minutes) else {
                throw .minutesOutOfRange(minutes)
            }
            return now.addingTimeInterval(TimeInterval(minutes * 60))
        case let .until(hour, minute):
            guard (0...23).contains(hour), (0...59).contains(minute),
                  let end = calendar.nextDate(
                      after: now,
                      matching: DateComponents(hour: hour, minute: minute, second: 0),
                      matchingPolicy: .nextTime
                  )
            else {
                throw .clockTimeOutOfRange(hour: hour, minute: minute)
            }
            return end
        }
    }
}
