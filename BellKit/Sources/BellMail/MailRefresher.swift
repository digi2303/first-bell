import BellCore
import BellSummary
import Foundation

public enum RefreshOutcome: Equatable, Sendable {
    case finished(failedAccounts: [String])
    case notAsked
    case denied
    case mailClosed
    case mailMissing
    case noAccounts
    case notResponding
}

public actor MailRefresher {
    public struct Limits: Sendable {
        public var firstRunWindow: TimeInterval = 48 * 3600
        public var firstRunCount = 50
        public var laterCount = 200
        public var accountTime: Duration = .seconds(25)
        public var headerTime: Duration = .seconds(10)
        public var processingTime: Duration = .seconds(240)
        public var launchTime: Duration = .seconds(20)
        public var emptyTime: Duration = .seconds(6)
        public var fetchTime: Duration = .seconds(25)
        public var shortestFetch: Duration = .seconds(6)
        public var shortestBriefFetch: Duration = .seconds(10)
        public var retryPause: Duration = .milliseconds(700)

        public init() {}
    }

    private let provider: any MailProvider
    private let store: BellStore
    private let summaries: SummaryService
    private let clock: BellClock
    private let limits: Limits
    private let library: PatternLibrary
    private let systemLanguage: @Sendable () -> String
    private var running: Task<RefreshOutcome, Never>?
    private var closing: Task<Void, Never>?

    public init(
        provider: any MailProvider, store: BellStore, summaries: SummaryService, clock: BellClock = BellClock(),
        limits: Limits = Limits(), library: PatternLibrary = .bundled,
        systemLanguage: @escaping @Sendable () -> String = { Locale.preferredLanguages.first ?? "en" }
    ) {
        self.provider = provider
        self.store = store
        self.summaries = summaries
        self.clock = clock
        self.limits = limits
        self.library = library
        self.systemLanguage = systemLanguage
    }

    public func refresh(asking: Bool = false, forBrief: Bool = false) async -> RefreshOutcome {
        if let running { return await running.value }
        let task = Task {
            await finishClosingMail()
            return await run(asking: asking, forBrief: forBrief)
        }
        running = task
        let outcome = await task.value
        running = nil
        closing = Task { await provider.closeMailIfUntouched() }
        return outcome
    }

    public func finishClosingMail() async {
        await closing?.value
    }

    private func run(asking: Bool, forBrief: Bool) async -> RefreshOutcome {
        let preferences = (try? await store.preferences()) ?? MailPreferences()
        var access = await provider.access(asking: asking)
        var hasOpenedMail = false
        if access == .mailClosed, asking || (forBrief && preferences.opensMailInBackground) {
            guard await provider.openMail() else { return .mailMissing }
            hasOpenedMail = true
            access = await provider.access(asking: asking)
            let start = ContinuousClock.now
            while access == .mailClosed, ContinuousClock.now - start < limits.launchTime {
                try? await Task.sleep(for: limits.retryPause)
                access = await provider.access(asking: asking)
            }
        }
        switch access {
        case .allowed: break
        case .notAsked: return .notAsked
        case .denied: return .denied
        case .mailClosed: return .mailClosed
        case .mailMissing: return .mailMissing
        }

        if hasOpenedMail { await waitForNewMail(atLeast: forBrief ? limits.shortestBriefFetch : limits.shortestFetch) }
        guard let inboxes = await inboxesWithRetry() else { return .notResponding }
        guard !inboxes.isEmpty else { return .noAccounts }
        guard let accounts = try? await store.mergeAccounts(inboxes.map(\.account)) else { return .notResponding }
        let included = Dictionary(uniqueKeysWithValues: accounts.filter(\.isIncluded).map { ($0.id, $0) })
        let chosen = inboxes.compactMap { inbox -> MailInbox? in
            guard let account = included[inbox.account.id] else { return nil }
            return MailInbox(account: account, messageCount: inbox.messageCount)
        }
        let ownAddresses = Set(accounts.flatMap(\.addresses))

        var failed: [String] = []
        await withTaskGroup(of: (String, Bool).self) { group in
            for inbox in chosen {
                group.addTask { (inbox.account.name, await self.read(inbox, ownAddresses: ownAddresses)) }
            }
            for await (name, succeeded) in group where !succeeded { failed.append(name) }
        }
        await processPending()
        return .finished(failedAccounts: failed.sorted())
    }

    private func waitForNewMail(atLeast shortest: Duration) async {
        let start = ContinuousClock.now
        var lastCount: Int?
        var quietChecks = 0
        while ContinuousClock.now - start < limits.fetchTime {
            let remaining = shortest - (ContinuousClock.now - start)
            try? await Task.sleep(for: remaining > .zero ? min(remaining, limits.retryPause) : limits.retryPause)
            guard let inboxes = try? await provider.inboxes() else { continue }
            let count = inboxes.map(\.messageCount).reduce(0, +)
            quietChecks = count == lastCount ? quietChecks + 1 : 0
            lastCount = count
            if quietChecks >= 3, ContinuousClock.now - start >= shortest { return }
        }
    }

    private func inboxesWithRetry() async -> [MailInbox]? {
        let start = ContinuousClock.now
        var latest: [MailInbox]?
        repeat {
            if let found = try? await provider.inboxes() {
                if !found.isEmpty { return found }
                latest = found
                if ContinuousClock.now - start >= limits.emptyTime { return found }
            }
            try? await Task.sleep(for: limits.retryPause)
        } while ContinuousClock.now - start < limits.launchTime
        return latest
    }

    private func classifier(ownAddresses: Set<String>) async -> MailClassifier {
        let preferences = (try? await store.preferences()) ?? MailPreferences()
        let rules = (try? await store.rules()) ?? []
        return MailClassifier(library: library, preferences: preferences, rules: rules, ownAddresses: ownAddresses)
    }

    nonisolated private func read(_ inbox: MailInbox, ownAddresses: Set<String>) async -> Bool {
        let account = inbox.account
        let now = clock.now()
        do {
            let seen = try await store.seenMessages(account: account.id)
            let isFirstRun = account.lastReadAt == nil
            let walk = try await InboxWalker(provider: provider).newMail(
                in: inbox, seen: seen, stopsAtSeen: !account.lastReadFailed,
                since: (account.lastReadAt ?? now).addingTimeInterval(-limits.firstRunWindow),
                limit: isFirstRun ? limits.firstRunCount : limits.laterCount, timeLimit: limits.accountTime
            )
            let classifier = await classifier(ownAddresses: ownAddresses)
            var items: [MailItem] = []
            let start = ContinuousClock.now
            for envelope in walk.envelopes {
                let hasTime = ContinuousClock.now - start < limits.headerTime
                let headers = !hasTime ? nil : (try? await provider.headers(account: account.id, libraryID: envelope.libraryID)).map(MailHeaders.init)
                items.append(makeItem(envelope, account: account.id, headers: headers, classifier: classifier))
            }
            try await store.saveNew(items, account: account.id)
            try await store.finishReading(account: account.id, at: now, failed: !walk.isComplete)
            return walk.isComplete
        } catch {
            try? await store.finishReading(account: account.id, at: now, failed: true)
            return false
        }
    }

    nonisolated private func makeItem(_ envelope: MailEnvelope, account: String, headers: MailHeaders?, classifier: MailClassifier) -> MailItem {
        let parsed = MailAddress.parse(envelope.sender)
        let sender = SenderResolver.resolve(name: parsed.name, address: parsed.address, headers: headers)
        let decision = classifier.classify(ClassifierInput(
            senderName: sender.name, senderAddress: sender.address, groupAddress: sender.groupAddress, subject: envelope.subject, headers: headers, body: nil
        ))
        let needsWork = decision.needsBody || decision.verdict == .important || decision.verdict == .maybe
        return MailItem(
            messageID: envelope.messageID, accountID: account, libraryID: envelope.libraryID,
            threadKey: headers?.threadRoot ?? envelope.messageID,
            senderName: sender.name, senderAddress: sender.address, subject: SecretRedactor.redact(envelope.subject),
            receivedAt: envelope.receivedAt, kind: decision.kind, verdict: decision.verdict, reason: decision.reason,
            stage: needsWork ? .pending : .ready
        )
    }

    public func processPending() async {
        guard await provider.access(asking: false) == .allowed else { return }
        guard let pending = try? await store.pendingItems(), !pending.isEmpty, let snapshot = try? store.snapshot() else { return }
        let included = Set(snapshot.accounts.filter(\.isIncluded).map(\.id))
        let ownAddresses = Set(snapshot.accounts.flatMap(\.addresses))
        let classifier = await classifier(ownAddresses: ownAddresses)
        await withTaskGroup(of: Void.self) { group in
            for (account, items) in Dictionary(grouping: pending, by: \.accountID) where included.contains(account) {
                group.addTask {
                    let start = ContinuousClock.now
                    for item in items where ContinuousClock.now - start < self.limits.processingTime { await self.process(item, classifier: classifier, preferences: snapshot.preferences) }
                }
            }
        }
    }

    nonisolated private func process(_ item: MailItem, classifier: MailClassifier, preferences: MailPreferences) async {
        do {
            let headers = MailHeaders(try await provider.headers(account: item.accountID, libraryID: item.libraryID))
            let body = MailTextCleaner.clean(try await provider.body(account: item.accountID, libraryID: item.libraryID))
            var item = item
            item.threadKey = headers.threadRoot ?? item.messageID
            let sender = SenderResolver.resolve(name: item.senderName, address: item.senderAddress, headers: headers)
            item.setSender(address: sender.address)
            let decision = classifier.classify(ClassifierInput(
                senderName: item.senderName, senderAddress: item.senderAddress,
                groupAddress: sender.groupAddress, subject: item.subject, headers: headers, body: body
            ))
            item.kind = decision.kind
            let isOwnDecision = [.ownChoice, .ownRuleAlways, .ownRuleNever].contains(item.reason)
            if !isOwnDecision {
                item.verdict = decision.verdict
                item.reason = decision.reason
            }
            if item.verdict == .security || item.kind == .security {
                item.subject = SecretRedactor.redact(item.subject, context: body)
            }
            if item.verdict == .security || item.verdict == .skipped {
                try await store.finish(item, deadline: nil)
                return
            }

            let text = item.subject + "\n" + body
            let finder = DeadlineFinder(calendar: clock.calendar, library: library)
            let mentions = finder.mentions(in: text, sentAt: item.receivedAt)
            let options = Array(finder.options(from: mentions).prefix(8))
            let request = SummaryRequest(
                sender: item.senderName.isEmpty ? item.senderAddress : item.senderName, subject: item.subject, body: body,
                languageCode: preferences.summaryLanguage ?? systemLanguage(), deadlineOptions: options.map(\.text)
            )
            if item.verdict == .maybe, !isOwnDecision, let isImportant = await summaries.isImportant(request, usesModel: preferences.usesModel) {
                item.verdict = isImportant ? .important : .skipped
                item.reason = isImportant ? .modelSaysImportant : .modelSaysUnimportant
                if !isImportant {
                    try await store.finish(item, deadline: nil)
                    return
                }
            }
            let summary = await summaries.summarize(request, usesModel: preferences.usesModel)
            item.sentence = summary.sentence
            item.sentenceSource = summary.isFromModel ? .model : .plain
            let isManipulative = item.verdict == .maybe && InstructionGuard.isFound(in: text)
            let deadline = isManipulative ? nil : chosenDeadline(summary.deadline, options: options, fallback: finder.bestWithoutModel(mentions))
            let event = isManipulative ? nil : finder.event(in: mentions, besides: deadline, sentAt: item.receivedAt)
            item.setEvent(event?.eventText, relativeTo: event?.isRelative == true ? event?.moment : nil)
            try await store.finish(item, deadline: deadline.map { ($0.moment, $0.text) })
        } catch {
            try? await store.countFailedAttempt(item)
        }
    }

    nonisolated private func chosenDeadline(_ choice: MailSummary.Choice, options: [DateMention], fallback: DateMention?) -> DateMention? {
        switch choice {
        case .option(let text): options.first { $0.text == text }
        case .noDeadline: (fallback?.strength ?? .neutral) >= .event ? fallback : nil
        case .notAsked: fallback
        }
    }
}
