import BellCore
import Foundation
import os

public struct ScriptedMail: Sendable {
    public var envelope: MailEnvelope
    public var headers: String
    public var body: String

    public init(id: Int, messageID: String? = nil, sender: String, subject: String, receivedAt: Date, headers: String = "", body: String) {
        envelope = MailEnvelope(libraryID: id, messageID: messageID ?? "\(id)@demo.example", sender: sender, subject: subject, receivedAt: receivedAt)
        self.headers = headers
        self.body = body
    }
}

public final class ScriptedMailProvider: MailProvider {
    public struct State: Sendable {
        public var access: MailAccess = .allowed
        public var accounts: [MailAccount] = []
        public var mail: [String: [ScriptedMail]] = [:]
        public var failingAccounts: Set<String> = []
        public var slowAccounts: [String: Duration] = [:]
        public var failingBodies: Set<Int> = []
        public var bodyReads = 0
        public var envelopeReads = 0
        public var opened = false
        public var closed = false
        public var arrivals: [ScriptedMail] = []

        public init() {}
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(_ state: State) {
        self.state = OSAllocatedUnfairLock(initialState: state)
    }

    public var current: State { state.withLock { $0 } }

    public func change(_ edit: @Sendable (inout State) -> Void) {
        state.withLock { edit(&$0) }
    }

    public func openMail() async -> Bool {
        state.withLock {
            $0.opened = true
            if $0.access == .mailClosed { $0.access = .allowed }
        }
        return true
    }

    public func closeMailIfUntouched() async {
        state.withLock {
            guard $0.opened else { return }
            $0.closed = true
            $0.access = .mailClosed
        }
    }

    public func access(asking: Bool) async -> MailAccess {
        state.withLock {
            if asking && $0.access == .notAsked { $0.access = .allowed }
            return $0.access
        }
    }

    public func inboxes() async throws -> [MailInbox] {
        state.withLock {
            if let first = $0.accounts.first?.id, !$0.arrivals.isEmpty { $0.mail[first, default: []].insert($0.arrivals.removeFirst(), at: 0) }
        }
        return current.accounts.map { MailInbox(account: $0, messageCount: current.mail[$0.id]?.count ?? 0) }
    }

    public func envelopes(account: String, positions: ClosedRange<Int>) async throws -> [MailEnvelope] {
        try await wait(for: account)
        state.withLock { $0.envelopeReads += 1 }
        let mail = current.mail[account] ?? []
        guard positions.lowerBound >= 1, positions.upperBound <= mail.count else { throw MailProviderError.notFound }
        return mail[(positions.lowerBound - 1)...(positions.upperBound - 1)].map(\.envelope)
    }

    public func headers(account: String, libraryID: Int) async throws -> String {
        try await wait(for: account)
        return try find(account, libraryID).headers
    }

    public func body(account: String, libraryID: Int) async throws -> String {
        try await wait(for: account)
        let fails = state.withLock {
            $0.bodyReads += 1
            return $0.failingBodies.contains(libraryID)
        }
        if fails { throw MailProviderError.timedOut }
        return try find(account, libraryID).body
    }

    private func wait(for account: String) async throws {
        if current.failingAccounts.contains(account) { throw MailProviderError.timedOut }
        if let delay = current.slowAccounts[account] { try await Task.sleep(for: delay) }
    }

    private func find(_ account: String, _ libraryID: Int) throws -> ScriptedMail {
        guard let mail = current.mail[account]?.first(where: { $0.envelope.libraryID == libraryID }) else { throw MailProviderError.notFound }
        return mail
    }
}
