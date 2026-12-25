import Foundation

public struct SummaryRequest: Sendable {
    public var sender: String
    public var subject: String
    public var body: String
    public var languageCode: String
    public var deadlineOptions: [String]

    public init(sender: String, subject: String, body: String, languageCode: String, deadlineOptions: [String] = []) {
        self.sender = sender
        self.subject = subject
        self.body = body
        self.languageCode = languageCode
        self.deadlineOptions = deadlineOptions
    }
}

public struct MailSummary: Equatable, Sendable {
    public enum Choice: Equatable, Sendable {
        case option(String)
        case noDeadline
        case notAsked
    }

    public var sentence: String
    public var deadline: Choice
    public var isFromModel: Bool

    public init(sentence: String, deadline: Choice, isFromModel: Bool) {
        self.sentence = sentence
        self.deadline = deadline
        self.isFromModel = isFromModel
    }
}

public protocol SummaryEngine: Sendable {
    func summarize(_ request: SummaryRequest) async throws -> MailSummary
}

public protocol ImportanceJudge: Sendable {
    func isImportant(_ request: SummaryRequest) async throws -> Bool
}

public enum SummaryMode: Equatable, Sendable {
    case model
    case systemTooOld
    case macNotSupported
    case turnedOff
    case downloading
    case languageMissing(String)
    case disabledByUser
}

public enum SummaryError: Error {
    case rejected([String])
}
