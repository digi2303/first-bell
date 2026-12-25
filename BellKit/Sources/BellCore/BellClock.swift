import Foundation

public struct BellClock: Sendable {
    public var now: @Sendable () -> Date
    public var calendar: Calendar

    public init(calendar: Calendar = .autoupdatingCurrent, now: @escaping @Sendable () -> Date = { Date() }) {
        self.calendar = calendar
        self.now = now
    }

    public static func fixed(_ date: Date, calendar: Calendar) -> BellClock {
        BellClock(calendar: calendar) { date }
    }
}
