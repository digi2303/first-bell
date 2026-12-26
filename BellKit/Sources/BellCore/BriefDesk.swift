import Foundation

public struct BriefDesk: Sendable {
    private let store: BellStore
    private let clock: BellClock

    private static let newMailWindow: TimeInterval = 48 * 3600
    private static let openItemDays = 14
    private static let alertHours = 7..<22
    private static let waitForBrief: TimeInterval = 3600
    private static let recapMailLimit = 10
    private static let quietAfterAdding: TimeInterval = 2 * 3600

    public init(store: BellStore, clock: BellClock) {
        self.store = store
        self.clock = clock
    }

    public func dueBrief() throws -> BriefOccurrence? {
        let snapshot = try store.snapshot()
        guard snapshot.accounts.contains(where: { $0.lastReadAt != nil }) else { return nil }
        return BriefSchedule(snapshot.briefPreferences, calendar: clock.calendar)
            .due(at: clock.now(), lastBrief: snapshot.briefs.filter { $0.kind != .weeklyRecap }.map(\.scheduledAt).max())
    }

    public func dueRecap() throws -> Date? {
        let snapshot = try store.snapshot()
        guard snapshot.accounts.contains(where: { $0.lastReadAt != nil }) else { return nil }
        return BriefSchedule(snapshot.briefPreferences, calendar: clock.calendar)
            .dueRecap(at: clock.now(), lastRecap: snapshot.briefs.filter { $0.kind == .weeklyRecap }.map(\.scheduledAt).max())
    }

    public func publishFirstBrief() async throws {
        guard try store.snapshot().briefs.isEmpty else { return }
        let now = clock.now()
        let kind: BriefKind = switch clock.calendar.component(.hour, from: now) {
        case ..<12: .morning
        case ..<18: .afterSchool
        default: .evening
        }
        _ = try await publish(BriefOccurrence(kind: kind, date: now))
    }

    public func publishRecap(_ date: Date, isMailMissing: Bool = false, failedAccounts: [String] = []) async throws {
        let snapshot = try store.snapshot()
        let start = clock.calendar.date(byAdding: .day, value: -7, to: date) ?? date
        let shown = snapshot.shown
        let finished = shown.filter { ($0.deadline?.doneAt).map { $0 > start } ?? false }
        let open = shown.openDeadlines(since: start, calendar: clock.calendar)
        let used = Set((finished + open).map(\.id))
        let mattered = shown
            .filter { $0.item.verdict == .important && !$0.item.isOwnDeadline && $0.item.receivedAt > start && !used.contains($0.id) }
            .sorted { ($0.item.reason.recapRank, $1.item.receivedAt) < ($1.item.reason.recapRank, $0.item.receivedAt) }
        var sections: [BriefSection] = []
        if !finished.isEmpty { sections.append(BriefSection(topic: .finished, entries: finished.map(entry))) }
        if !open.isEmpty { sections.append(BriefSection(topic: .openItems, entries: open.map(entry))) }
        if !mattered.isEmpty {
            let hidden = mattered.count - Self.recapMailLimit
            sections.append(BriefSection(topic: .weekMail, entries: mattered.prefix(Self.recapMailLimit).map(entry), moreCount: hidden > 0 ? hidden : nil))
        }
        let content = BriefContent(sections: sections, isMailMissing: isMailMissing, failedAccounts: failedAccounts)
        _ = try await store.saveBrief(Brief(kind: .weeklyRecap, scheduledAt: date, createdAt: clock.now(), content: content), covering: [])
    }

    public func publish(_ occurrence: BriefOccurrence, isMailMissing: Bool = false, failedAccounts: [String] = []) async throws -> BriefNotice? {
        let now = clock.now()
        let snapshot = try store.snapshot()
        let shown = snapshot.shown
        let fresh = shown.filter { !$0.item.isOwnDeadline && $0.item.briefedAt == nil && $0.item.receivedAt > now.addingTimeInterval(-Self.newMailWindow) }
        let important = fresh.filter { $0.item.verdict == .important && !$0.isDone }
        let today = clock.calendar.startOfDay(for: now)
        let open = shown.openDeadlines(now: now, calendar: clock.calendar)

        func daysAway(_ mail: MailWithDeadline) -> Int? {
            guard let day = mail.deadline?.moment?.startOfDay(in: clock.calendar) else { return nil }
            return clock.calendar.dateComponents([.day], from: today, to: day).day
        }

        var due: [MailWithDeadline] = []
        var sections: [BriefSection] = []
        var used = Set<Int64>()
        func add(_ topic: BriefSection.Topic, _ mails: [MailWithDeadline]) {
            let remaining = mails.filter { used.insert($0.id).inserted }
            if !remaining.isEmpty { sections.append(BriefSection(topic: topic, entries: remaining.map(entry))) }
        }

        switch occurrence.kind {
        case .morning:
            due = open.filter { (daysAway($0) ?? 1) <= 0 }
            add(.dueToday, due)
        case .afterSchool:
            add(.newAssignments, important.filter { $0.item.kind == .newAssignment })
        case .evening:
            due = open.filter { daysAway($0) == 1 }
            add(.dueTomorrow, due)
            add(.openItems, open.filter { (daysAway($0) ?? .max) <= Self.openItemDays })
        case .weeklyRecap:
            break
        }
        add(.newMail, important)
        add(.security, fresh.filter { $0.item.verdict == .security && !$0.isDone })

        let content = BriefContent(sections: sections, isMailMissing: isMailMissing, failedAccounts: failedAccounts)
        let brief = try await store.saveBrief(
            Brief(kind: occurrence.kind, scheduledAt: occurrence.date, createdAt: now, content: content), covering: fresh.compactMap(\.item.id)
        )
        let newDue = due.filter { $0.deadline?.notifiedAt == nil }
        guard let id = brief.id, !important.isEmpty || !newDue.isEmpty else { return nil }
        let lines = sections.filter { $0.topic != .security && $0.topic != .openItems }.flatMap(\.entries).map(line)
        return BriefNotice(
            briefID: id, kind: occurrence.kind, newMailCount: important.count, dueCount: due.count,
            lines: lines, deadlineIDs: (due + important.filter { isNear($0, now: now) }).compactMap(\.deadline?.id)
        )
    }

    public func deadlineNotice() throws -> DeadlineNotice? {
        let now = clock.now()
        let snapshot = try store.snapshot()
        guard snapshot.briefPreferences.deadlineAlerts, Self.alertHours.contains(clock.calendar.component(.hour, from: now)) else { return nil }
        let near = snapshot.shown.openDeadlines(now: now, calendar: clock.calendar).filter { mail in
            let isJustAdded = mail.item.isOwnDeadline && mail.item.receivedAt > now.addingTimeInterval(-Self.quietAfterAdding)
            return mail.deadline?.notifiedAt == nil && isNear(mail, now: now) && !isJustAdded
        }
        guard !near.isEmpty else { return nil }
        if let next = BriefSchedule(snapshot.briefPreferences, calendar: clock.calendar).next(after: now), next.kind != .afterSchool,
           next.date.timeIntervalSince(now) <= Self.waitForBrief,
           near.allSatisfy({ ($0.deadline?.moment?.latest(in: clock.calendar) ?? now) > next.date }) { return nil }
        return DeadlineNotice(deadlineIDs: near.compactMap(\.deadline?.id), lines: near.map(entry).map(line))
    }

    private func isNear(_ mail: MailWithDeadline, now: Date) -> Bool {
        guard let latest = mail.deadline?.moment?.latest(in: clock.calendar) else { return false }
        return latest > now && latest <= now.addingTimeInterval(24 * 3600)
    }

    private func entry(_ mail: MailWithDeadline) -> BriefEntry {
        let text = mail.item.sentenceSource == .model ? mail.item.sentence ?? mail.item.subject : mail.item.subject
        return BriefEntry(
            id: mail.id, messageID: mail.item.messageID, sender: mail.item.senderName.isEmpty ? mail.item.senderAddress : mail.item.senderName,
            text: text, subject: text == mail.item.subject ? nil : mail.item.subject,
            due: mail.deadline?.moment, dueText: mail.deadline?.originalText
        )
    }

    private func line(_ entry: BriefEntry) -> String { entry.sender.isEmpty ? entry.text : "\(entry.sender): \(entry.text)" }
}

public extension MailSnapshot {
    var shown: [MailWithDeadline] {
        let hidden = Set(accounts.filter { !$0.isIncluded }.map(\.id))
        return visible.filter { !hidden.contains($0.item.accountID) }
    }
}

public extension [MailWithDeadline] {
    static var overdueDays: Int { 2 }

    func recentlyDone(days: Int, now: Date, calendar: Calendar) -> [MailWithDeadline] {
        let oldest = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        return filter { ($0.item.doneAt ?? .distantPast) > oldest }
            .sorted { ($0.item.doneAt ?? now, $0.item.receivedAt) > ($1.item.doneAt ?? now, $1.item.receivedAt) }
    }

    func missedOwnDeadlines(now: Date, calendar: Calendar) -> [MailWithDeadline] {
        let current = Set(openDeadlines(now: now, calendar: calendar).map(\.id))
        return openDeadlines(since: .distantPast, calendar: calendar).filter { $0.item.isOwnDeadline && !current.contains($0.id) }
    }

    func openDeadlines(now: Date, calendar: Calendar) -> [MailWithDeadline] {
        openDeadlines(since: calendar.date(byAdding: .day, value: -Self.overdueDays, to: now) ?? now, calendar: calendar)
    }

    func openDeadlines(since oldest: Date, calendar: Calendar) -> [MailWithDeadline] {
        filter { mail in
            guard mail.item.verdict == .important, let deadline = mail.deadline, deadline.doneAt == nil, let moment = deadline.moment else { return false }
            return moment.latest(in: calendar) >= oldest
        }
        .sorted { ($0.deadline?.moment?.latest(in: calendar) ?? oldest) < ($1.deadline?.moment?.latest(in: calendar) ?? oldest) }
    }
}

private extension VerdictReason {
    var recapRank: Int {
        switch self {
        case .ownChoice, .ownRuleAlways, .markedTeacher: 0
        case .schoolStaff, .coursework: 1
        case .schoolAlert, .schoolPerson: 2
        default: 3
        }
    }
}
