import BellCore
import Foundation

public struct MailInbox: Sendable, Equatable {
    public var account: MailAccount
    public var messageCount: Int

    public init(account: MailAccount, messageCount: Int) {
        self.account = account
        self.messageCount = messageCount
    }
}

public struct MailEnvelope: Sendable, Equatable {
    public var libraryID: Int
    public var messageID: String
    public var sender: String
    public var subject: String
    public var receivedAt: Date

    public init(libraryID: Int, messageID: String, sender: String, subject: String, receivedAt: Date) {
        self.libraryID = libraryID
        self.messageID = messageID
        self.sender = sender
        self.subject = subject
        self.receivedAt = receivedAt
    }
}

public enum MailAccess: Equatable, Sendable {
    case allowed
    case notAsked
    case denied
    case mailClosed
    case mailMissing
}

public enum MailProviderError: Error, Equatable {
    case timedOut
    case notFound
    case mailError(Int)
}

public protocol MailProvider: Sendable {
    func openMail() async -> Bool
    func closeMailIfUntouched() async
    func access(asking: Bool) async -> MailAccess
    func inboxes() async throws -> [MailInbox]
    func envelopes(account: String, positions: ClosedRange<Int>) async throws -> [MailEnvelope]
    func headers(account: String, libraryID: Int) async throws -> String
    func body(account: String, libraryID: Int) async throws -> String
}
