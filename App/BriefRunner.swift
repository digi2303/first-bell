import AppKit
import BellCore
import IOKit.ps

@MainActor
final class BriefRunner {
    struct RefreshResult {
        var isMailMissing: Bool
        var failedAccounts: [String]
    }

    private let store: BellStore
    private let desk: BriefDesk
    private let clock: BellClock
    private let notifier: Notifier
    private let refresh: (_ forBrief: Bool) async -> RefreshResult
    private var loop: Task<Void, Never>?
    private var sleeper: Task<Void, Never>?
    private var observers: [Task<Void, Never>] = []
    private var activity: (any NSObjectProtocol)?
    private var lastPrune: Date?
    private let startedAt: Date

    var lastRefresh: Date?

    private static let networkPause: Duration = .seconds(20)

    init(store: BellStore, clock: BellClock, notifier: Notifier, refresh: @escaping (_ forBrief: Bool) async -> RefreshResult) {
        self.store = store
        self.clock = clock
        self.notifier = notifier
        self.refresh = refresh
        startedAt = clock.now()
        desk = BriefDesk(store: store, clock: clock)
    }

    func start() {
        guard loop == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Briefs at fixed times")
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            observers.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) { self?.recheck() }
            })
        }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                await self?.pause()
            }
        }
    }

    func recheck() {
        sleeper?.cancel()
    }

    private var isSavingPower: Bool {
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return true }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return source as String == kIOPMBatteryPowerKey
    }

    private func pause() async {
        let now = clock.now()
        let preferences = (try? store.snapshot().briefPreferences) ?? BriefPreferences()
        let next = BriefSchedule(preferences, calendar: clock.calendar).nextMoment(after: now)
        let wait = RefreshPlan(isSavingPower: isSavingPower).wait(from: now, lastRefresh: lastRefresh ?? now, nextBrief: next)
        let continuous = ContinuousClock.now
        let awake = SuspendingClock.now
        let task = Task { _ = try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(min(wait * 0.1, 30)), clock: .continuous) }
        sleeper = task
        await task.value
        let timeAsleep = (ContinuousClock.now - continuous) - (SuspendingClock.now - awake)
        if timeAsleep > .seconds(30) { try? await Task.sleep(for: Self.networkPause) }
    }

    private func tick() async {
        let now = clock.now()
        await prune(at: now)
        let dueDates = [(try? desk.dueBrief())?.date, try? desk.dueRecap()]
        let isBriefDue = dueDates[0] != nil
        let isRecapDue = dueDates[1] != nil
        var result = RefreshResult(isMailMissing: false, failedAccounts: [])
        if isBriefDue || isRecapDue || RefreshPlan(isSavingPower: isSavingPower).isRefreshDue(at: now, lastRefresh: lastRefresh) {
            result = await refresh(dueDates.contains { $0.map { $0 >= startedAt } ?? false })
            lastRefresh = clock.now()
        }
        let showsContent = (try? store.snapshot().briefPreferences.showsContentInNotifications) ?? false
        if isBriefDue, let occurrence = try? desk.dueBrief() {
            let notice = try? await desk.publish(occurrence, isMailMissing: result.isMailMissing, failedAccounts: result.failedAccounts)
            if let notice, await notifier.post(notice, showsContent: showsContent) {
                try? await store.markNotified(notice.deadlineIDs, at: clock.now())
            }
        }
        if isRecapDue, let date = try? desk.dueRecap() {
            try? await desk.publishRecap(date, isMailMissing: result.isMailMissing, failedAccounts: result.failedAccounts)
        }
        if let notice = try? desk.deadlineNotice(), await notifier.post(notice, showsContent: showsContent) {
            try? await store.markNotified(notice.deadlineIDs, at: clock.now())
        }
    }

    private func prune(at now: Date) async {
        if let lastPrune, clock.calendar.isDate(lastPrune, inSameDayAs: now) { return }
        lastPrune = now
        let days = (try? store.snapshot().briefPreferences.historyDays) ?? BriefPreferences().historyDays
        guard let oldest = clock.calendar.date(byAdding: .day, value: -days, to: now) else { return }
        try? await store.prune(olderThan: oldest)
    }
}
