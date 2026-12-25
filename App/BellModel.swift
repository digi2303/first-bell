import AppKit
import BellCore
import BellMail
import BellSummary
import Observation

@MainActor
@Observable
final class BellModel {
    enum Phase: Equatable {
        case starting
        case ready
        case notAsked
        case denied
        case mailClosed
        case mailMissing
        case noAccounts
        case notResponding
        case storageFailed
    }

    enum Section: Hashable, CaseIterable {
        case today
        case deadlines
        case history
        case skipped
    }

    enum KeeperProblem {
        case remindersDenied
        case calendarDenied
        case failed
    }

    private(set) var phase = Phase.starting
    private(set) var board = MailBoard()
    private(set) var skipped: [MailItem] = []
    private(set) var accounts: [MailAccount] = []
    private(set) var rules: [MailRule] = []
    private(set) var preferences = MailPreferences()
    private(set) var failedAccounts: [String] = []
    private(set) var isRefreshing = false
    private(set) var couldNotSave = false
    private(set) var now: Date
    private(set) var briefs: [Brief] = []
    private(set) var deadlines: [MailWithDeadline] = []
    private(set) var unclearDeadlines: [MailWithDeadline] = []
    private(set) var doneDeadlines: [MailWithDeadline] = []
    private(set) var briefPreferences = BriefPreferences()
    private(set) var notificationPermission = Notifier.Permission.unknown
    private(set) var keeperProblem: KeeperProblem?
    var section = Section.today
    var openBriefID: Int64?

    let isDemo: Bool
    private let store: BellStore?
    private let refresher: MailRefresher?
    private let summaries: SummaryService
    private let clock: BellClock
    private var snapshot = MailSnapshot()
    private var tasks: [Task<Void, Never>] = []
    private var runningRefresh: Task<Void, Never>?
    private var runner: BriefRunner?
    private let notifier: Notifier?
    private let keeper: any TaskKeeper
    private var openMainWindow: (() -> Void)?
    private var isWaitingForWindow = false

    private static let freshFor: TimeInterval = 5 * 60

    init(store: BellStore?, provider: any MailProvider, summaries: SummaryService, notifier: Notifier? = nil, keeper: any TaskKeeper = DemoTaskKeeper(), clock: BellClock = BellClock(), isDemo: Bool = false) {
        self.notifier = notifier
        self.keeper = keeper
        self.store = store
        self.summaries = summaries
        self.clock = clock
        self.isDemo = isDemo
        now = clock.now()
        refresher = store.map { MailRefresher(provider: provider, store: $0, summaries: summaries, clock: clock, systemLanguage: { Self.macLanguage }) }
        if store == nil { phase = .storageFailed }
    }

    static func launch(arguments: [String]) -> BellModel {
        let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        if arguments.contains("--demo") || isPreview { return demo(arguments: arguments) }
        let folder = URL.applicationSupportDirectory.appending(path: "First Bell", directoryHint: .isDirectory)
        let model = BellModel(
            store: try? BellStore(folder: folder), provider: AppleMailProvider(), summaries: SummaryService(), notifier: Notifier(), keeper: AppleTaskKeeper()
        )
        model.start()
        return model
    }

    static func demo(arguments: [String] = []) -> BellModel {
        var state = DemoInbox.state(now: Date(), isTurkish: Bundle.main.preferredLocalizations.first == "tr")
        if arguments.contains("--not-asked") { state.access = .notAsked }
        if arguments.contains("--denied") { state.access = .denied }
        if arguments.contains("--no-accounts") { state.accounts = [] }
        if arguments.contains("--empty") { state.mail = [:] }
        if arguments.contains("--one-fails") { state.failingAccounts = ["home"] }
        if arguments.contains("--slow") { state.slowAccounts = ["school": .seconds(2), "home": .seconds(2)] }
        let summaries = arguments.contains("--plain") ? SummaryService.plainOnly : SummaryService()
        let model = BellModel(store: try? BellStore(), provider: ScriptedMailProvider(state), summaries: summaries, isDemo: true)
        if arguments.contains("--offer") { model.notificationPermission = .notAsked }
        if arguments.contains("--history") { model.show(.history) }
        model.start(schoolDomain: arguments.contains("--no-school") ? nil : DemoInbox.schoolDomain)
        return model
    }

    nonisolated static var macLanguage: String { Locale.preferredLanguages.first ?? "en" }

    func start(schoolDomain: String? = nil) {
        guard let store, tasks.isEmpty else { return }
        tasks.append(Task { [weak self] in
            do {
                for try await snapshot in store.snapshots() { self?.show(snapshot) }
            } catch {
                self?.phase = .storageFailed
            }
        })
        tasks.append(Task { [weak self, clock] in
            try? await store.updateBriefPreferences(at: clock.now()) { _ in }
            if let schoolDomain { try? await store.updatePreferences { $0.schoolDomains = [schoolDomain] } }
            guard let self else { return }
            if isDemo {
                await refresh()
                await publishDemoBriefs()
            } else {
                await checkNotifications()
                startRunner(store)
            }
        })
    }

    private func startRunner(_ store: BellStore) {
        guard let notifier else { return }
        notifier.onOpen = { [weak self] target in
            switch target {
            case .brief(let id):
                self?.openBriefID = id
                self?.show(.history)
            case .deadlines: self?.show(.deadlines)
            }
        }
        let runner = BriefRunner(store: store, clock: clock, notifier: notifier) { [weak self] in
            guard let self else { return BriefRunner.RefreshResult(isMailMissing: true, failedAccounts: []) }
            await refresh()
            return BriefRunner.RefreshResult(isMailMissing: phase != .ready, failedAccounts: failedAccounts)
        }
        self.runner = runner
        runner.start()
    }

    private func publishDemoBriefs() async {
        guard let store, phase == .ready else { return }
        let desk = BriefDesk(store: store, clock: clock)
        for (kind, hours) in [(BriefKind.evening, 20.0), (.morning, 9.0)] {
            _ = try? await desk.publish(BriefOccurrence(kind: kind, date: clock.now().addingTimeInterval(-hours * 3600)))
        }
    }

    func connectWindow(_ open: @escaping () -> Void) {
        openMainWindow = open
        guard isWaitingForWindow else { return }
        isWaitingForWindow = false
        show(section)
    }

    func show(_ section: Section) {
        self.section = section
        guard let openMainWindow else {
            isWaitingForWindow = true
            return
        }
        openMainWindow()
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var hasNewBrief: Bool {
        briefs.first.map { $0.openedAt == nil && !$0.content.isEmpty } ?? false
    }

    func markBriefsOpened() {
        guard briefs.contains(where: { $0.openedAt == nil }) else { return }
        let date = clock.now()
        save { try await $0.openBriefs(at: date) }
    }

    var offersNotifications: Bool {
        phase == .ready && notificationPermission == .notAsked && !briefPreferences.hidesNotificationOffer
    }

    func checkNotifications() async {
        guard let notifier else { return }
        notificationPermission = await notifier.permission()
    }

    func askForNotifications() {
        Task {
            guard let notifier else { return }
            notificationPermission = await notifier.ask()
        }
    }

    func openNotificationSettings() {
        openSettings("x-apple.systempreferences:com.apple.Notifications-Settings.extension")
    }

    func openKeeperSettings(_ problem: KeeperProblem) {
        let pane = problem == .remindersDenied ? "Privacy_Reminders" : "Privacy_Calendars"
        openSettings("x-apple.systempreferences:com.apple.preference.security?\(pane)")
    }

    func changeBriefPreferences(_ change: @escaping @Sendable (inout BriefPreferences) -> Void) {
        guard let store else { return }
        let date = clock.now()
        Task {
            do {
                try await store.updateBriefPreferences(at: date, change)
                couldNotSave = false
            } catch {
                couldNotSave = true
            }
            runner?.recheck()
        }
    }

    func addToReminders(_ mail: MailWithDeadline) {
        guard let deadline = mail.deadline, let id = deadline.id, let entry = keeperEntry(mail), deadline.reminderAddedAt == nil else { return }
        keep(problem: .remindersDenied) { try await $0.markInReminders(id, identifier: $1, at: $2) } add: { await $0.addReminder(entry, replacing: deadline.reminderID) }
    }

    func addToCalendar(_ mail: MailWithDeadline) {
        guard let deadline = mail.deadline, let id = deadline.id, let entry = keeperEntry(mail), deadline.calendarAddedAt == nil else { return }
        keep(problem: .calendarDenied) { store, _, date in try await store.markInCalendar(id, at: date) } add: { await $0.addEvent(entry) }
    }

    private func keeperEntry(_ mail: MailWithDeadline) -> KeeperEntry? {
        guard let moment = mail.deadline?.moment else { return nil }
        return KeeperEntry(title: mail.item.subject, notes: mail.item.displaySender, moment: moment)
    }

    private var isKeeping: Bool { keeping != nil }
    private var keeping: Task<Void, Never>?

    private func keep(problem: KeeperProblem, mark: @escaping @MainActor (BellStore, String, Date) async throws -> Void, add: @escaping @MainActor (any TaskKeeper) async -> KeeperResult) {
        guard let store, !isKeeping else { return }
        keeperProblem = nil
        keeping = Task {
            switch await add(keeper) {
            case .added(let identifier):
                do {
                    try await mark(store, identifier, clock.now())
                } catch {
                    couldNotSave = true
                }
            case .denied: keeperProblem = problem
            case .failed: keeperProblem = .failed
            }
            keeping = nil
        }
    }

    func dismissKeeperProblem() {
        keeperProblem = nil
    }

    private func show(_ snapshot: MailSnapshot) {
        self.snapshot = snapshot
        now = clock.now()
        rebuildBoard()
        let hidden = Set(snapshot.accounts.filter { !$0.isIncluded }.map(\.id))
        skipped = snapshot.skipped.filter { !hidden.contains($0.accountID) }
        accounts = snapshot.accounts
        rules = snapshot.rules
        preferences = snapshot.preferences
        briefPreferences = snapshot.briefPreferences
        briefs = snapshot.briefs
    }

    private func rebuildBoard() {
        board = MailBoard(snapshot, now: now, calendar: clock.calendar)
        let shown = snapshot.shown
        deadlines = shown.openDeadlines(now: now, calendar: clock.calendar)
        unclearDeadlines = board.important.filter { $0.deadline != nil && $0.deadline?.moment == nil && $0.deadline?.doneAt == nil }
        doneDeadlines = shown.filter { $0.deadline?.doneAt != nil }.sorted { ($0.deadline?.doneAt ?? now) > ($1.deadline?.doneAt ?? now) }
    }

    var lastUpdated: Date? {
        accounts.filter(\.isIncluded).compactMap(\.lastReadAt).max()
    }

    var summaryMode: SummaryMode {
        summaries.mode(languageCode: preferences.summaryLanguage ?? Self.macLanguage, usesModel: preferences.usesModel)
    }

    var suggestedSchoolDomains: [String] {
        PatternLibrary.bundled.suggestedSchoolDomains(for: accounts)
            .filter { !preferences.schoolDomains.contains($0) && !preferences.dismissedDomainSuggestions.contains($0) }
    }

    func popoverOpened() {
        now = clock.now()
        rebuildBoard()
        markBriefsOpened()
        Task { await checkNotifications() }
        guard phase == .ready, let lastUpdated, now.timeIntervalSince(lastUpdated) < Self.freshFor else {
            Task { await refresh() }
            return
        }
    }

    func refresh(asking: Bool = false) async {
        if let runningRefresh { return await runningRefresh.value }
        let task = Task { await read(asking: asking) }
        runningRefresh = task
        await task.value
        runningRefresh = nil
    }

    private func read(asking: Bool) async {
        guard let refresher else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let outcome = await refresher.refresh(asking: asking)
        runner?.lastRefresh = clock.now()
        failedAccounts = []
        switch outcome {
        case .finished(let failed):
            failedAccounts = failed
            phase = .ready
        case .notAsked: phase = .notAsked
        case .denied: phase = .denied
        case .mailClosed: phase = .mailClosed
        case .mailMissing: phase = .mailMissing
        case .noAccounts: phase = .noAccounts
        case .notResponding: phase = .notResponding
        }
    }

    func canOpen(_ messageID: String) -> Bool {
        !isDemo && messageID.contains("@")
    }

    func open(_ messageID: String) {
        let identifier = messageID.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
        guard let encoded = "<\(identifier)>".addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "message://\(encoded)") else { return }
        NSWorkspace.shared.open(url)
    }

    func openMailApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openAutomationSettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    private func openSettings(_ address: String) {
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }

    func setDone(_ isDone: Bool, deadline: Deadline) {
        guard let id = deadline.id else { return }
        let date = isDone ? clock.now() : nil
        save { try await $0.setDone(id, at: date) }
    }

    func choose(_ verdict: Verdict, for item: MailItem) {
        guard let id = item.id else { return }
        save(thenProcess: verdict != .skipped) { try await $0.choose(verdict, for: id) }
    }

    func addRule(_ rule: MailRule) {
        save { try await $0.addRule(rule) }
    }

    func deleteRule(_ rule: MailRule) {
        guard let id = rule.id else { return }
        save(thenProcess: true) { try await $0.deleteRule(id) }
    }

    func makeRule(_ scope: MailRule.Scope, for item: MailItem) -> MailRule {
        let value = switch scope {
        case .sender: item.senderAddress
        case .domain: item.senderDomain
        case .kind: item.kind.rawValue
        }
        return MailRule(action: .never, scope: scope, value: value, createdAt: clock.now())
    }

    func isTeacher(_ address: String) -> Bool {
        preferences.teacherAddresses.contains(address)
    }

    func setTeacher(_ isTeacher: Bool, address: String) {
        changePreferences {
            $0.teacherAddresses.removeAll { $0 == address }
            if isTeacher { $0.teacherAddresses.append(address) }
        }
    }

    func setAccount(_ account: MailAccount, included: Bool) {
        save { try await $0.setAccount(account.id, included: included) }
        if included { Task { await refresh() } }
    }

    func changePreferences(_ change: @escaping @Sendable (inout MailPreferences) -> Void) {
        save(thenProcess: true) { try await $0.updatePreferences(change) }
    }

    private func save(thenProcess: Bool = false, _ work: @escaping @Sendable (BellStore) async throws -> Void) {
        guard let store else { return }
        Task {
            do {
                try await work(store)
                couldNotSave = false
            } catch {
                couldNotSave = true
            }
            if thenProcess { await refresher?.processPending() }
        }
    }
}
