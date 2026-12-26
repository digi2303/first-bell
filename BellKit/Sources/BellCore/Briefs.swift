import Foundation
import GRDB

public enum BriefKind: String, Codable, CaseIterable, Sendable, DatabaseValueConvertible {
    case morning
    case afterSchool
    case evening
    case weeklyRecap

    public static let daily: [BriefKind] = [.morning, .afterSchool, .evening]
}

public struct BriefTime: Codable, Equatable, Sendable {
    public var isOn: Bool
    public var hour: Int
    public var minute: Int

    public init(isOn: Bool = true, hour: Int, minute: Int) {
        self.isOn = isOn
        self.hour = hour
        self.minute = minute
    }
}

public struct BriefPreferences: Codable, Equatable, Sendable {
    public var morning = BriefTime(hour: 7, minute: 15)
    public var afterSchool = BriefTime(hour: 16, minute: 30)
    public var evening = BriefTime(hour: 20, minute: 30)
    public var weeklyRecap = BriefTime(hour: 20, minute: 30)
    public var deadlineAlerts = true
    public var showsContentInNotifications = false
    public var showsContentInWidget = false
    public var offersDone = true
    public var offersReminders = true
    public var offersCalendar = true
    public var historyDays = 90
    public var doneDays = 7
    public var hidesNotificationOffer = false
    public var activeSince: Date?

    public init() {}

    public subscript(_ kind: BriefKind) -> BriefTime {
        get {
            switch kind {
            case .morning: morning
            case .afterSchool: afterSchool
            case .evening: evening
            case .weeklyRecap: weeklyRecap
            }
        }
        set {
            switch kind {
            case .morning: morning = newValue
            case .afterSchool: afterSchool = newValue
            case .evening: evening = newValue
            case .weeklyRecap: weeklyRecap = newValue
            }
        }
    }

    var times: [BriefTime] { BriefKind.allCases.map { self[$0] } }
}

public struct BriefOccurrence: Equatable, Sendable {
    public var kind: BriefKind
    public var date: Date

    public init(kind: BriefKind, date: Date) {
        self.kind = kind
        self.date = date
    }
}

public struct BriefSchedule: Sendable {
    private let preferences: BriefPreferences
    private let calendar: Calendar

    private static let recapStaysFor: TimeInterval = 48 * 3600

    public init(_ preferences: BriefPreferences, calendar: Calendar) {
        self.preferences = preferences
        self.calendar = calendar
    }

    private func occurrences(on day: Date) -> [BriefOccurrence] {
        BriefKind.daily.compactMap { kind in
            let time = preferences[kind]
            guard time.isOn, let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: calendar.startOfDay(for: day)) else { return nil }
            return BriefOccurrence(kind: kind, date: date)
        }
        .sorted { $0.date < $1.date }
    }

    public func due(at now: Date, lastBrief: Date?) -> BriefOccurrence? {
        let floor = max(lastBrief ?? .distantPast, preferences.activeSince ?? .distantPast)
        return occurrences(on: now).last { $0.date <= now }.flatMap { $0.date > floor ? $0 : nil }
    }

    public func next(after now: Date) -> BriefOccurrence? {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return (occurrences(on: now) + occurrences(on: tomorrow)).first { $0.date > now }
    }

    public func dueRecap(at now: Date, lastRecap: Date?) -> Date? {
        let floor = max(lastRecap ?? .distantPast, preferences.activeSince ?? .distantPast)
        guard let latest = recap(from: now.addingTimeInterval(1), direction: .backward), latest > floor,
              now.timeIntervalSince(latest) <= Self.recapStaysFor else { return nil }
        return latest
    }

    public func nextMoment(after now: Date) -> Date? {
        [next(after: now)?.date, recap(from: now, direction: .forward)].compactMap { $0 }.min()
    }

    private func recap(from date: Date, direction: Calendar.SearchDirection) -> Date? {
        let time = preferences.weeklyRecap
        guard time.isOn else { return nil }
        let sunday = DateComponents(hour: time.hour, minute: time.minute, second: 0, weekday: 1)
        return calendar.nextDate(after: date, matching: sunday, matchingPolicy: .nextTime, direction: direction)
    }
}

public struct BriefEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: Int64
    public var messageID: String
    public var sender: String
    public var text: String
    public var subject: String?
    public var due: DueMoment?
    public var dueText: String?
}

public struct BriefSection: Codable, Equatable, Identifiable, Sendable {
    public enum Topic: String, Codable, Sendable {
        case dueToday
        case dueTomorrow
        case newAssignments
        case newMail
        case openItems
        case security
        case finished
        case weekMail
    }

    public var topic: Topic
    public var entries: [BriefEntry]
    public var moreCount: Int?
    public var id: Topic { topic }
}

public struct BriefContent: Codable, Equatable, Sendable {
    public var sections: [BriefSection]
    public var isMailMissing: Bool
    public var failedAccounts: [String]

    public var isEmpty: Bool { sections.isEmpty }
}

public struct Brief: Codable, Identifiable, Equatable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "brief"

    public var id: Int64?
    public var kind: BriefKind
    public var scheduledAt: Date
    public var createdAt: Date
    public var content: BriefContent
    public var openedAt: Date?

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

public struct BriefNotice: Equatable, Sendable {
    public var briefID: Int64
    public var kind: BriefKind
    public var newMailCount: Int
    public var dueCount: Int
    public var lines: [String]
    public var deadlineIDs: [Int64]
}

public struct DeadlineNotice: Equatable, Sendable {
    public var deadlineIDs: [Int64]
    public var lines: [String]
}
