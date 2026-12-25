import Foundation

public struct RefreshPlan: Sendable {
    public static let normalInterval: TimeInterval = 30 * 60
    public static let savingInterval: TimeInterval = 60 * 60
    private static let shortestWait: TimeInterval = 5

    public var isSavingPower: Bool

    public init(isSavingPower: Bool) {
        self.isSavingPower = isSavingPower
    }

    private var interval: TimeInterval { isSavingPower ? Self.savingInterval : Self.normalInterval }

    public func isRefreshDue(at now: Date, lastRefresh: Date?) -> Bool {
        guard let lastRefresh, lastRefresh <= now else { return true }
        return now.timeIntervalSince(lastRefresh) >= interval
    }

    public func wait(from now: Date, lastRefresh: Date, nextBrief: Date?) -> TimeInterval {
        let refresh = lastRefresh.addingTimeInterval(interval)
        return min(max(min(refresh, nextBrief ?? refresh).timeIntervalSince(now), Self.shortestWait), interval)
    }
}
