import Foundation

public enum Diagnostics {
    public static func report(_ snapshot: MailSnapshot, facts: [(name: String, value: String)], now: Date) -> String {
        let lastRead = snapshot.accounts.compactMap(\.lastReadAt).max().map { "\(Int(now.timeIntervalSince($0) / 60)) minutes ago" } ?? "never"
        let shown = snapshot.visible.filter { !$0.item.isOwnDeadline }
        let own: [(name: String, value: String)] = [
            ("Accounts", "\(snapshot.accounts.count)"),
            ("Accounts in use", "\(snapshot.accounts.filter(\.isIncluded).count)"),
            ("Accounts that failed last time", "\(snapshot.accounts.filter(\.lastReadFailed).count)"),
            ("Last read", lastRead),
            ("Messages read", "\(snapshot.readCount)"),
            ("Mail shown", "\(shown.count)"),
            ("Mail skipped", "\(snapshot.skipped.count)"),
            ("Mail waiting", "\((shown.map(\.item) + snapshot.skipped).filter { $0.stage == .pending }.count)"),
            ("Deadlines", "\(shown.filter { $0.deadline != nil }.count)"),
            ("Own deadlines", "\(snapshot.visible.count - shown.count)"),
            ("Briefs kept", "\(snapshot.briefs.count)"),
            ("Rules", "\(snapshot.rules.count)"),
            ("Mode", snapshot.preferences.role.rawValue),
            ("School domains", "\(snapshot.preferences.schoolDomains.count)")
        ]
        return (["First Bell diagnostics"] + (facts + own).map { "\($0.name): \($0.value)" }).joined(separator: "\n")
    }
}
