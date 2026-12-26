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
        done = shown.recentlyDone(days: snapshot.briefPreferences.doneDays, now: now, calendar: calendar)
        let dueSoonIDs = Set(dueSoon.map(\.id))
        for mail in shown where !dueSoonIDs.contains(mail.id) && !mail.item.isOwnDeadline && !mail.isDone {
            guard mail.item.receivedAt >= oldest else { continue }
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

public extension MailSnapshot {
    func importantArrivals(since earlier: MailSnapshot) -> [MailWithDeadline] {
        let accountsReadBefore = Set(earlier.accounts.filter { $0.lastReadAt != nil }.map(\.id))
        let known = Set((earlier.visible.map(\.item) + earlier.skipped).filter { $0.verdict == .important || $0.stage == .ready }.compactMap(\.id))
        return shown.filter { mail in
            guard let id = mail.item.id, !known.contains(id), accountsReadBefore.contains(mail.item.accountID) else { return false }
            return mail.item.verdict == .important && mail.item.reason != .ownChoice && !mail.item.isOwnDeadline && !mail.isDone
        }
    }
}
