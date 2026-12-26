import Foundation
import GRDB

public enum MailKind: String, Codable, CaseIterable, Sendable, DatabaseValueConvertible {
    case submissionReceipt
    case newAssignment
    case dueSoon
    case workReturned
    case teacherComment
    case coursework
    case person
    case security
    case newsletter
    case unclear
    case ownDeadline
}

public enum Verdict: String, Codable, Sendable, DatabaseValueConvertible {
    case important
    case security
    case maybe
    case skipped
}

public enum VerdictReason: String, Codable, CaseIterable, Sendable, DatabaseValueConvertible {
    case ownRuleAlways
    case ownRuleNever
    case ownChoice
    case receipt
    case schoolAlert
    case alertSwitchedOff
    case coursework
    case markedTeacher
    case schoolStaff
    case schoolPerson
    case directPerson
    case securityNotice
    case bulk
    case modelSaysImportant
    case modelSaysUnimportant
    case unclear
}

public enum ProcessingStage: String, Codable, Sendable, DatabaseValueConvertible {
    case pending
    case ready
}

public enum SentenceSource: String, Codable, Sendable, DatabaseValueConvertible {
    case model
    case plain
}

public struct MailAccount: Codable, Identifiable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "account"

    public var id: String
    public var name: String
    public var addresses: [String]
    public var isIncluded: Bool
    public var lastReadAt: Date?
    public var lastReadFailed: Bool

    public init(id: String, name: String, addresses: [String], isIncluded: Bool = true, lastReadAt: Date? = nil, lastReadFailed: Bool = false) {
        self.id = id
        self.name = name
        self.addresses = addresses.map { $0.lowercased() }
        self.isIncluded = isIncluded
        self.lastReadAt = lastReadAt
        self.lastReadFailed = lastReadFailed
    }
}

public struct MailItem: Codable, Identifiable, Hashable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "mailItem"

    public var id: Int64?
    public var messageID: String
    public var accountID: String
    public var libraryID: Int
    public var threadKey: String
    public var senderName: String
    public var senderAddress: String
    public var senderDomain: String
    public var subject: String
    public var receivedAt: Date
    public var kind: MailKind
    public var verdict: Verdict
    public var reason: VerdictReason
    public var stage: ProcessingStage
    public var attempts: Int
    public var sentence: String?
    public var sentenceSource: SentenceSource?
    public var eventText: String?
    public var eventYear: Int?
    public var eventMonth: Int?
    public var eventDay: Int?
    public var briefedAt: Date?
    public var doneAt: Date?

    public init(
        id: Int64? = nil, messageID: String, accountID: String, libraryID: Int, threadKey: String,
        senderName: String, senderAddress: String, subject: String, receivedAt: Date,
        kind: MailKind, verdict: Verdict, reason: VerdictReason, stage: ProcessingStage,
        attempts: Int = 0, sentence: String? = nil, sentenceSource: SentenceSource? = nil
    ) {
        self.id = id
        self.messageID = messageID
        self.accountID = accountID
        self.libraryID = libraryID
        self.threadKey = threadKey
        self.senderName = senderName
        self.senderAddress = senderAddress.lowercased()
        senderDomain = MailAddress.domain(of: senderAddress)
        self.subject = subject
        self.receivedAt = receivedAt
        self.kind = kind
        self.verdict = verdict
        self.reason = reason
        self.stage = stage
        self.attempts = attempts
        self.sentence = sentence
        self.sentenceSource = sentenceSource
    }

    public init(ownDeadline title: String, at date: Date) {
        let identifier = "own-\(UUID().uuidString)"
        self.init(
            messageID: identifier, accountID: "", libraryID: 0, threadKey: identifier, senderName: "", senderAddress: "", subject: title,
            receivedAt: date, kind: .ownDeadline, verdict: .important, reason: .ownChoice, stage: .ready
        )
    }

    public var isOwnDeadline: Bool { kind == .ownDeadline }

    public mutating func setSender(address: String) {
        senderAddress = address.lowercased()
        senderDomain = MailAddress.domain(of: address)
    }

    public var eventDate: DueMoment? {
        guard let eventYear, let eventMonth, let eventDay else { return nil }
        return DueMoment(year: eventYear, month: eventMonth, day: eventDay)
    }

    public mutating func setEvent(_ text: String?, relativeTo moment: DueMoment?) {
        eventText = text
        eventYear = moment?.year
        eventMonth = moment?.month
        eventDay = moment?.day
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

public struct Deadline: Codable, Identifiable, Hashable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "deadline"

    public var id: Int64?
    public var mailItemID: Int64
    public var threadKey: String
    public var year: Int?
    public var month: Int?
    public var day: Int?
    public var hour: Int?
    public var minute: Int?
    public var originalText: String
    public var previousText: String?
    public var doneAt: Date?
    public var notifiedAt: Date?
    public var reminderID: String?
    public var reminderAddedAt: Date?
    public var calendarAddedAt: Date?

    public init(id: Int64? = nil, mailItemID: Int64, threadKey: String, moment: DueMoment?, originalText: String, previousText: String? = nil, doneAt: Date? = nil) {
        self.id = id
        self.mailItemID = mailItemID
        self.threadKey = threadKey
        year = moment?.year
        month = moment?.month
        day = moment?.day
        hour = moment?.hour
        minute = moment?.minute
        self.originalText = originalText
        self.previousText = previousText
        self.doneAt = doneAt
    }

    public var moment: DueMoment? {
        guard let year, let month, let day else { return nil }
        return DueMoment(year: year, month: month, day: day, hour: hour, minute: minute)
    }

    mutating func move(to moment: DueMoment) {
        year = moment.year
        month = moment.month
        day = moment.day
        hour = moment.hour
        minute = moment.minute
        notifiedAt = nil
        reminderAddedAt = nil
        calendarAddedAt = nil
    }

    mutating func keepState(of other: Deadline) {
        doneAt = doneAt ?? other.doneAt
        notifiedAt = notifiedAt ?? other.notifiedAt
        reminderID = reminderID ?? other.reminderID
        reminderAddedAt = reminderAddedAt ?? other.reminderAddedAt
        calendarAddedAt = calendarAddedAt ?? other.calendarAddedAt
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

public struct MailRule: Codable, Identifiable, Hashable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "mailRule"

    public enum Action: String, Codable, Sendable, DatabaseValueConvertible {
        case always
        case never
    }

    public enum Scope: String, Codable, Sendable, DatabaseValueConvertible {
        case sender
        case domain
        case kind
    }

    public var id: Int64?
    public var action: Action
    public var scope: Scope
    public var value: String
    public var createdAt: Date

    public init(id: Int64? = nil, action: Action, scope: Scope, value: String, createdAt: Date) {
        self.id = id
        self.action = action
        self.scope = scope
        self.value = scope == .kind ? value : value.lowercased()
        self.createdAt = createdAt
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    public func matches(address: String, kind: MailKind) -> Bool {
        switch scope {
        case .sender: address.lowercased() == value
        case .domain: MailAddress.domain(of: address, isWithin: value)
        case .kind: kind.rawValue == value
        }
    }
}

public enum MailAddress {
    public static func domain(of address: String) -> String {
        address.lowercased().split(separator: "@").last.map(String.init) ?? ""
    }

    public static func domain(of address: String, isWithin parent: String) -> Bool {
        let domain = domain(of: address)
        return !parent.isEmpty && (domain == parent || domain.hasSuffix("." + parent))
    }

    public static func parse(_ sender: String) -> (name: String, address: String) {
        let trimmed = sender.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let open = trimmed.lastIndex(of: "<"), let close = trimmed.lastIndex(of: ">"), open < close else {
            return ("", trimmed.lowercased())
        }
        let address = trimmed[trimmed.index(after: open)..<close].trimmingCharacters(in: .whitespaces).lowercased()
        let name = trimmed[..<open].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        return (name, address)
    }
}

public enum SchoolRole: String, Codable, CaseIterable, Sendable {
    case student
    case teacher
}

public enum DomainAudience: String, Codable, CaseIterable, Sendable {
    case everyone
    case teachers
    case students
}

public struct MailPreferences: Codable, Equatable, Sendable {
    public var role = SchoolRole.student
    public var newAssignmentAlerts = true
    public var dueSoonAlerts = true
    public var workReturnedAlerts = true
    public var teacherCommentAlerts = true
    public var opensMailInBackground = true
    public var usesModel = true
    public var summaryLanguage: String?
    public var schoolDomains: [String] = []
    public var domainAudiences: [String: DomainAudience] = [:]
    public var dismissedDomainSuggestions: [String] = []
    public var teacherAddresses: [String] = []

    public init() {}

    public func isMarkedTeacher(_ address: String) -> Bool {
        role == .student && teacherAddresses.contains(address)
    }

    public func isSchool(_ address: String) -> Bool {
        schoolDomains.contains { MailAddress.domain(of: address, isWithin: $0) }
    }

    public func audience(of domain: String) -> DomainAudience {
        schoolDomains.contains(domain) ? domainAudiences[domain] ?? .everyone : .everyone
    }

    public mutating func removeSchoolDomain(_ domain: String) {
        schoolDomains.removeAll { $0 == domain }
        domainAudiences[domain] = nil
    }

    public func suggestedRole(for accounts: [MailAccount]) -> SchoolRole? {
        let audiences = Set(accounts.filter(\.isIncluded).flatMap(\.addresses).map { audience(of: MailAddress.domain(of: $0)) })
        let suggestion: SchoolRole
        switch (audiences.contains(.teachers), audiences.contains(.students)) {
        case (true, false): suggestion = .teacher
        case (false, true): suggestion = .student
        default: return nil
        }
        return suggestion == role ? nil : suggestion
    }

    public func allows(_ kind: MailKind) -> Bool {
        switch kind {
        case .newAssignment: newAssignmentAlerts
        case .dueSoon: dueSoonAlerts
        case .workReturned: workReturnedAlerts
        case .teacherComment: teacherCommentAlerts
        default: true
        }
    }
}
