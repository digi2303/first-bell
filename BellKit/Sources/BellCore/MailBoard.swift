import Foundation

public struct MailBoard: Equatable, Sendable {
    public var dueSoon: [MailWithDeadline] = []
    public var important: [MailWithDeadline] = []
    public var maybe: [MailWithDeadline] = []
    public var security: [MailItem] = []
    public var done: [MailWithDeadline] = []

    public static let dueSoonDays = 3
    public static let recentDays = 3

    public init() {}

    public init(_ snapshot: MailSnapshot, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let dueLimit = calendar.date(byAdding: .day, value: Self.dueSoonDays + 1, to: today) ?? now
        let oldest = calendar.date(byAdding: .day, value: -Self.recentDays, to: today) ?? now

        let shown = snapshot.shown
        dueSoon = shown.openDeadlines(now: now, calendar: calendar).filter { ($0.deadline?.moment?.startOfDay(in: calendar) ?? dueLimit) < dueLimit }
        let dueSoonIDs = Set(dueSoon.map(\.id))
        for mail in shown where !dueSoonIDs.contains(mail.id) && !mail.item.isOwnDeadline {
            guard mail.item.receivedAt >= oldest else { continue }
            guard !mail.isDone else {
                if mail.item.verdict != .skipped { done.append(mail) }
                continue
            }
            switch mail.item.verdict {
            case .important: important.append(mail)
            case .maybe: maybe.append(mail)
            case .security: security.append(mail.item)
            case .skipped: break
            }
        }
    }

    public var isEmpty: Bool { dueSoon.isEmpty && important.isEmpty && maybe.isEmpty && security.isEmpty }
}
