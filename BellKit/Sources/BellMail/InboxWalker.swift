import Foundation

struct InboxWalker: Sendable {
    struct Result: Sendable {
        var envelopes: [MailEnvelope]
        var isComplete: Bool
    }

    let provider: any MailProvider
    var batchSize = 20

    func newMail(in inbox: MailInbox, seen: Set<String>, stopsAtSeen: Bool, since: Date, limit: Int, timeLimit: Duration) async throws -> Result {
        let count = inbox.messageCount
        guard count > 0 else { return Result(envelopes: [], isComplete: true) }
        let start = ContinuousClock.now
        let account = inbox.account.id
        var newestFirst = true
        if count > 1 {
            let first = try await provider.envelopes(account: account, positions: 1...1).first
            let last = try await provider.envelopes(account: account, positions: count...count).first
            if let first, let last { newestFirst = first.receivedAt >= last.receivedAt }
        }

        var found: [MailEnvelope] = []
        var identifiers = Set<String>()
        var offset = 0
        while offset < count {
            if ContinuousClock.now - start > timeLimit { return Result(envelopes: found, isComplete: false) }
            let size = min(batchSize, count - offset)
            let positions = newestFirst ? (offset + 1)...(offset + size) : (count - offset - size + 1)...(count - offset)
            let batch = try await provider.envelopes(account: account, positions: positions)
            let ordered = newestFirst ? batch : batch.reversed()
            offset += size

            let isSorted = zip(ordered, ordered.dropFirst()).allSatisfy { $0.receivedAt >= $1.receivedAt }
            let fresh = ordered.filter { $0.receivedAt >= since && !seen.contains($0.messageID) }
            for envelope in fresh where identifiers.insert(envelope.messageID).inserted {
                found.append(envelope)
                if found.count == limit { return Result(envelopes: found, isComplete: true) }
            }
            let reachedOld = ordered.contains { $0.receivedAt < since }
            let reachedSeen = stopsAtSeen && ordered.contains { seen.contains($0.messageID) }
            if isSorted ? (reachedOld || reachedSeen) : fresh.isEmpty { break }
        }
        return Result(envelopes: found, isComplete: true)
    }
}
