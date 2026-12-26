import BellGlance
import Foundation

extension Glance {
    public init?(_ snapshot: MailSnapshot, now: Date, calendar: Calendar, language: String) {
        guard snapshot.setup.isMailConnected || !snapshot.accounts.isEmpty else { return nil }
        let showsContent = snapshot.briefPreferences.showsContentInWidget
        let shown = snapshot.shown
        let dues = shown.openDeadlines(since: now, calendar: calendar).compactMap { mail -> Due? in
            guard let moment = mail.deadline?.moment else { return nil }
            return Due(
                year: moment.year, month: moment.month, day: moment.day, hour: moment.hour, minute: moment.minute,
                title: showsContent ? mail.item.subject : nil
            )
        }
        let today = calendar.startOfDay(for: now)
        let important = shown.filter { $0.item.verdict == .important && !$0.isDone && !$0.item.isOwnDeadline && $0.item.receivedAt >= today }.map(\.item.receivedAt)
        let updatedAt = snapshot.accounts.filter(\.isIncluded).compactMap(\.lastReadAt).max()
        self.init(dues: dues, importantMail: important, updatedAt: updatedAt, language: language)
    }
}
