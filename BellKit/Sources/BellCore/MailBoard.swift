import Foundation

public struct MailBoard: Equatable, Sendable {
    public var dueSoon: [MailWithDeadline] = []
    public var important: [MailWithDeadline] = []
    public var maybe: [MailWithDeadline] = []
    public var security: [MailItem] = []

    public static let dueSoonDays = 3
    public static let recentDays = 3

    public init() {}

    public init(_ snapshot: MailSnapshot, now: Date, calendar: Calendar) {
        let hidden = Set(snapshot.accounts.filter { !$0.isIncluded }.map(\.id))
        let today = calendar.startOfDay(for: now)
        let dueLimit = calendar.date(byAdding: .day, value: Self.dueSoonDays + 1, to: today) ?? now
        let oldest = calendar.date(byAdding: .day, value: -Self.recentDays, to: today) ?? now

        for mail in snapshot.visible where !hidden.contains(mail.item.accountID) {
            if mail.item.verdict == .important, let deadline = mail.deadline, deadline.doneAt == nil, let moment = deadline.moment,
               moment.latest(in: calendar) >= now, moment.startOfDay(in: calendar) < dueLimit {
                dueSoon.append(mail)
                continue
            }
            guard mail.item.receivedAt >= oldest else { continue }
            switch mail.item.verdict {
            case .important: important.append(mail)
            case .maybe: maybe.append(mail)
            case .security: security.append(mail.item)
            case .skipped: break
            }
        }
        dueSoon.sort { ($0.deadline?.moment?.latest(in: calendar) ?? now) < ($1.deadline?.moment?.latest(in: calendar) ?? now) }
    }

    public var isEmpty: Bool { dueSoon.isEmpty && important.isEmpty && maybe.isEmpty && security.isEmpty }
}
