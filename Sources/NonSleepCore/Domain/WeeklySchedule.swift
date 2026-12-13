public struct WeeklySchedule: Codable, Hashable, Sendable {
    public static let validWeekdays = 1...7
    public static let validMinutes = 0..<(24 * 60)

    public enum ValidationError: Error, Equatable {
        case weekdayOutOfRange(Int)
        case minuteOutOfRange(Int)
    }

    public let weekdays: Set<Int>
    public let startMinute: Int
    public let endMinute: Int

    public init(weekdays: Set<Int>, startMinute: Int, endMinute: Int) throws {
        if let weekday = weekdays.first(where: { !Self.validWeekdays.contains($0) }) {
            throw ValidationError.weekdayOutOfRange(weekday)
        }
        for minute in [startMinute, endMinute] where !Self.validMinutes.contains(minute) {
            throw ValidationError.minuteOutOfRange(minute)
        }
        self.weekdays = weekdays
        self.startMinute = startMinute
        self.endMinute = endMinute
    }

    public var isAllDay: Bool { startMinute == endMinute }
    public var crossesMidnight: Bool { endMinute < startMinute }

    private enum CodingKeys: String, CodingKey {
        case weekdays, startMinute, endMinute
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                weekdays: container.decode(Set<Int>.self, forKey: .weekdays),
                startMinute: container.decode(Int.self, forKey: .startMinute),
                endMinute: container.decode(Int.self, forKey: .endMinute)
            )
        } catch let error as ValidationError {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Invalid weekly schedule: \(error)")
            )
        }
    }
}
