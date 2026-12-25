import Foundation

public struct DueMoment: Codable, Hashable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int
    public var hour: Int?
    public var minute: Int?

    public init(year: Int, month: Int, day: Int, hour: Int? = nil, minute: Int? = nil) {
        self.year = year
        self.month = month
        self.day = day
        self.hour = hour
        self.minute = minute
    }

    public init(day date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
    }

    public var hasTime: Bool { hour != nil }

    public var isValid: Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return DateComponents(calendar: calendar, year: year, month: month, day: day).isValidDate
    }

    public func startOfDay(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    public func latest(in calendar: Calendar) -> Date {
        let start = startOfDay(in: calendar)
        if let hour {
            return calendar.date(bySettingHour: hour, minute: minute ?? 0, second: 0, of: start) ?? start
        }
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? start
    }

    public func at(hour: Int, minute: Int) -> DueMoment {
        DueMoment(year: year, month: month, day: day, hour: hour, minute: minute)
    }
}
