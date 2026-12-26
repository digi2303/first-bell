import AppKit
import BellCore
import BellGlance
import BellMail
import BellSummary
import Observation
import WidgetKit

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
    private(set) var bellSwings = 0
    private(set) var couldNotSave = false
    private(set) var now: Date
    private(set) var briefs: [Brief] = []
    private(set) var deadlines: [MailWithDeadline] = []
    private(set) var unclearDeadlines: [MailWithDeadline] = []
    private(set) var doneDeadlines: [MailWithDeadline] = []
    private(set) var missedDeadlines: [MailWithDeadline] = []
    private(set) var briefPreferences = BriefPreferences()
    private(set) var notificationPermission = Notifier.Permission.unknown
    private(set) var keeperProblem: KeeperProblem?
    private(set) var setup = SetupProgress()
    private(set) var readCount = 0
    private(set) var isBuildingFirstBrief = false
    private(set) var isDeleting = false
    private(set) var checkup: [CheckupLine] = []
    private(set) var isCheckingSetup = false
    let loginItem = LoginItem()
    var section = Section.today
    var openBriefID: Int64?
    var deadlineDraft: DeadlineDraft?

    let isDemo: Bool
    private var showsSetupInDemo = false
    private var hasOwnDeadlineInDemo = false
    private var closeMailInDemo: (() -> Void)?
    private var deliverMailInDemo: (() -> Void)?
    private var opensMailInDemo = false
    private(set) var showsSettingsInDemo = false
    private let store: BellStore?
    private let refresher: MailRefresher?
    private let summaries: SummaryService
    private let clock: BellClock
    private var snapshot = MailSnapshot()
    private var tasks: [Task<Void, Never>] = []
    private var runningRefresh: Task<Void, Never>?
    private var runner: BriefRunner?
    private let notifier: Notifier?
    let keeper: any TaskKeeper
    private var openWindow: ((String) -> Void)?
    private var waitingWindow: String?
    let updater = Updater()
    private var hasOfferedSetup = false
    private let glanceFile = GlanceFile(folder: dataFolder.appending(path: GlanceFile.folderName))
    private var lastGlance: Glance?
    private var hasUpdatedWidget = false

    private static let freshFor: TimeInterval = 5 * 60

    init(store: BellStore?, provider: any MailProvider, summaries: SummaryService, notifier: Notifier? = nil, keeper: any TaskKeeper = DemoTaskKeeper(), clock: BellClock = BellClock(), isDemo: Bool = false) {
        self.notifier = notifier
        self.keeper = keeper
        self.store = store
        self.summaries = summaries
        self.clock = clock
        self.isDemo = isDemo
        now = clock.now()
        var limits = MailRefresher.Limits()
        if isDemo {
            limits.shortestFetch = .seconds(1)
            limits.shortestBriefFetch = .seconds(1)
        }
        refresher = store.map { [limits] in
            MailRefresher(provider: provider, store: $0, summaries: summaries, clock: clock, limits: limits, systemLanguage: { Self.macLanguage })
        }
        if store == nil { phase = .storageFailed }
    }

    static func launch(arguments: [String]) -> BellModel {
        let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        if arguments.contains("--demo") || isPreview { return demo(arguments: arguments) }
        let model = BellModel(
            store: try? BellStore(folder: dataFolder), provider: AppleMailProvider(), summaries: SummaryService(), notifier: Notifier(), keeper: AppleTaskKeeper()
        )
        model.updater.start()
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
        let lateMail = arguments.contains("--new-mail") ? state.mail["school"]?.removeFirst() : nil
        if arguments.contains("--slow") { state.slowAccounts = ["school": .milliseconds(300), "home": .milliseconds(300)] }
        let summaries = arguments.contains("--plain") ? SummaryService.plainOnly : SummaryService()
        let provider = ScriptedMailProvider(state)
        let model = BellModel(store: try? BellStore(), provider: provider, summaries: summaries, isDemo: true)
        if arguments.contains("--mail-closed") { model.closeMailInDemo = { provider.change { $0.access = .mailClosed } } }
        if let lateMail { model.deliverMailInDemo = { provider.change { $0.mail["school"]?.insert(lateMail, at: 0) } } }
        if arguments.contains("--offer") { model.notificationPermission = .notAsked }
        if arguments.contains("--today") { model.show(.today) }
        if arguments.contains("--history") { model.show(.history) }
        if arguments.contains("--deadlines") { model.show(.deadlines) }
        if arguments.contains("--own-deadline") { model.hasOwnDeadlineInDemo = true }
        if arguments.contains("--openable") { model.opensMailInDemo = true }
        if arguments.contains("--setup") { model.showsSetupInDemo = true }
        if arguments.contains("--settings") { model.showsSettingsInDemo = true }
        if arguments.contains("--help-window") { model.openHelp() }
        model.start { preferences in
            if arguments.contains("--teacher") { preferences.role = .teacher }
            if !arguments.contains("--no-school") { preferences.schoolDomains = [DemoInbox.schoolDomain] }
            if arguments.contains("--domain-types") {
                preferences.schoolDomains = [DemoInbox.schoolDomain, DemoInbox.studentDomain]
                preferences.domainAudiences = [DemoInbox.schoolDomain: .teachers, DemoInbox.studentDomain: .students]
            }
        }
        return model
    }

    nonisolated static var dataFolder: URL { URL.applicationSupportDirectory.appending(path: "First Bell", directoryHint: .isDirectory) }

    nonisolated static var macLanguage: String { Locale.preferredLanguages.first ?? "en" }

    func start(preparing: (@Sendable (inout MailPreferences) -> Void)? = nil) {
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
            if let preparing { try? await store.updatePreferences(preparing) }
            guard let self else { return }
            if isDemo {
                guard !showsSetupInDemo else { return }
                try? await store.updateSetup { $0.isMailConnected = true; $0.isFinished = true }
                if hasOwnDeadlineInDemo { await addDemoDeadlines(to: store) }
                await refresh()
                await publishDemoBriefs()
                if let closeMailInDemo {
                    closeMailInDemo()
                    await refresh()
                }
                if let deliverMailInDemo {
                    try? await Task.sleep(for: .seconds(2))
                    deliverMailInDemo()
                    await refresh()
                }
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
        let runner = BriefRunner(store: store, clock: clock, notifier: notifier) { [weak self] forBrief in
            guard let self else { return BriefRunner.RefreshResult(isMailMissing: true, failedAccounts: []) }
            await refresh(forBrief: forBrief)
            return BriefRunner.RefreshResult(isMailMissing: phase != .ready, failedAccounts: failedAccounts)
        }
        self.runner = runner
        runner.start()
    }

    private func addDemoDeadlines(to store: BellStore) async {
        let isTurkish = Self.appLanguage == "tr"
        let now = clock.now()
        func day(_ distance: Int) -> DueMoment {
            DueMoment(day: clock.calendar.date(byAdding: .day, value: distance, to: now) ?? now, calendar: clock.calendar)
        }
        try? await store.addDeadline(isTurkish ? "Matematik \u{00E7}al\u{0131}\u{015F}ma k\u{00E2}\u{011F}\u{0131}d\u{0131}" : "Math worksheet", due: day(1).at(hour: 9, minute: 0), at: now)
        try? await store.addDeadline(isTurkish ? "K\u{00FC}t\u{00FC}phane kitab\u{0131}n\u{0131} geri ver" : "Return the library book", due: day(-6), at: now)
    }

    private func publishDemoBriefs() async {
        guard let store, phase == .ready else { return }
        let desk = BriefDesk(store: store, clock: clock)
        for (kind, hours) in [(BriefKind.evening, 20.0), (.morning, 9.0)] {
            _ = try? await desk.publish(BriefOccurrence(kind: kind, date: clock.now().addingTimeInterval(-hours * 3600)))
        }
        try? await desk.publishRecap(clock.now().addingTimeInterval(-15 * 3600))
    }

    func connectWindows(_ open: @escaping (String) -> Void) {
        openWindow = open
        guard let waitingWindow else { return }
        self.waitingWindow = nil
        openWindow(named: waitingWindow)
    }

    private func openWindow(named name: String) {
        guard let openWindow else {
            waitingWindow = name
            return
        }
        openWindow(name)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func openHelp() { openWindow(named: WindowName.help) }
    func openSetup() { openWindow(named: WindowName.setup) }

    func show(_ section: Section) {
        self.section = section
        openWindow(named: WindowName.main)
    }

    func open(_ link: WidgetLink) {
        hasOfferedSetup = true
        switch link {
        case .deadlines: show(.deadlines)
        case .setup: openSetup()
        }
    }

    var hasNewBrief: Bool {
        briefs.contains { $0.openedAt == nil && !$0.content.isEmpty }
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
        setup = snapshot.setup
        readCount = snapshot.readCount
        updateWidget()
        offerSetup()
    }

    private func updateWidget() {
        guard !isDemo else { return }
        let glance = Glance(snapshot, now: now, calendar: clock.calendar, language: Self.appLanguage)
        guard !hasUpdatedWidget || glance != lastGlance else { return }
        do {
            if let glance { try glanceFile.write(glance) } else { try glanceFile.remove() }
            hasUpdatedWidget = true
            lastGlance = glance
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            hasUpdatedWidget = false
        }
    }

    private func rebuildBoard() {
        board = MailBoard(snapshot, now: now, calendar: clock.calendar)
        let shown = snapshot.shown
        deadlines = shown.openDeadlines(now: now, calendar: clock.calendar)
        unclearDeadlines = board.important.filter { $0.deadline != nil && $0.deadline?.moment == nil && $0.deadline?.doneAt == nil }
        missedDeadlines = shown.missedOwnDeadlines(now: now, calendar: clock.calendar)
        doneDeadlines = shown.compactMap(\.withDoneDeadline)
            .recentlyDone(days: snapshot.briefPreferences.doneDays, now: now, calendar: clock.calendar)
    }

    var lastUpdated: Date? {
        accounts.filter(\.isIncluded).compactMap(\.lastReadAt).max()
    }

    var summaryMode: SummaryMode {
        summaries.mode(languageCode: preferences.summaryLanguage ?? Self.macLanguage, usesModel: preferences.usesModel)
    }

    var suggestedSchoolDomains: [String] {
        PatternLibrary.bundled.openDomainSuggestions(for: accounts, preferences: preferences)
    }

    var suggestedRole: SchoolRole? { preferences.suggestedRole(for: accounts) }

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

    func refresh(asking: Bool = false, forBrief: Bool = false) async {
        while let runningRefresh {
            await runningRefresh.value
            guard asking || forBrief, phase != .ready else { return }
        }
        let task = Task {
            await read(asking: asking, forBrief: forBrief)
            runningRefresh = nil
        }
        runningRefresh = task
        await task.value
    }

    private func read(asking: Bool, forBrief: Bool) async {
        guard let refresher, let store, !isDeleting else { return }
        if asking {
            try? await store.updateSetup { $0.isMailConnected = true }
        } else if let current = try? store.snapshot(), !current.setup.isMailConnected, current.accounts.isEmpty {
            phase = .notAsked
            return
        }
        isRefreshing = true
        defer { isRefreshing = false }
        let earlier = try? store.snapshot()
        let outcome = await refresher.refresh(asking: asking, forBrief: forBrief)
        if let earlier, let current = try? store.snapshot(), !current.importantArrivals(since: earlier).isEmpty { bellSwings += 1 }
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
        (!isDemo || opensMailInDemo) && messageID.contains("@")
    }

    func open(_ messageID: String) {
        guard !isDemo else { return }
        let identifier = messageID.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
        guard let encoded = "<\(identifier)>".addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "message://\(encoded)") else { return }
        Task {
            await refresher?.finishClosingMail()
            NSWorkspace.shared.open(url)
        }
    }

    func openMailApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openAutomationSettings() {
        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    func openSettings(_ address: String) {
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }

    private func offerSetup() {
        guard !hasOfferedSetup else { return }
        hasOfferedSetup = true
        if !setup.isFinished, !isDemo || showsSetupInDemo { openSetup() }
    }

    func goTo(_ step: SetupStep) {
        save { try await $0.updateSetup { $0.step = step } }
    }

    func finishSetup() {
        save { try await $0.updateSetup { $0.isFinished = true } }
    }

    func restartSetup() {
        save { try await $0.updateSetup { $0.step = .welcome } }
        openSetup()
    }

    func buildFirstBrief() async {
        guard let store, briefs.isEmpty, setupFacts.isMailRead, !isBuildingFirstBrief else { return }
        isBuildingFirstBrief = true
        defer { isBuildingFirstBrief = false }
        do {
            try await BriefDesk(store: store, clock: clock).publishFirstBrief()
        } catch {
            couldNotSave = true
        }
    }

    func checkEverything() async {
        guard let store else {
            checkup = checkupContext.lines(isStorageSound: false)
            return
        }
        guard !isCheckingSetup else { return }
        isCheckingSetup = true
        defer { isCheckingSetup = false }
        await refresh(asking: true)
        await checkNotifications()
        loginItem.check()
        accounts = (try? store.snapshot().accounts) ?? accounts
        checkup = checkupContext.lines(isStorageSound: await store.isSound())
    }

    func apply(_ fix: CheckupLine.Fix) {
        switch fix {
        case .automationSettings: openAutomationSettings()
        case .openMail: openMailApp()
        case .notificationSettings: openNotificationSettings()
        case .allowNotifications: askForNotifications()
        case .turnOnLogin: loginItem.set(true)
        case .loginSettings: loginItem.openSettings()
        case .reminderSettings: openKeeperSettings(.remindersDenied)
        case .calendarSettings: openKeeperSettings(.calendarDenied)
        }
    }

    func diagnostics() -> String {
        #if arch(arm64)
        let processor = "Apple silicon"
        #else
        let processor = "Intel"
        #endif
        let facts = [
            ("App", appVersion), ("macOS", ProcessInfo.processInfo.operatingSystemVersionString), ("Built for", processor),
            ("App language", Self.appLanguage), ("Mail state", "\(phase)"), ("Summaries", "\(summaryMode)"),
            ("Notifications", "\(notificationPermission)"), ("Opens at login", "\(loginItem.isOn)"),
            ("Reminders", "\(keeper.reminderAccess)"), ("Calendar", "\(keeper.calendarAccess)")
        ]
        return Diagnostics.report(snapshot, facts: facts, now: clock.now())
    }

    func showDataFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([Self.dataFolder])
    }

    func deleteEverything() async {
        guard let store, !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        await runningRefresh?.value
        do {
            try await store.deleteEverything()
        } catch {
            couldNotSave = true
            return
        }
        try? await store.updateBriefPreferences(at: clock.now()) { _ in }
        notifier?.removeAll()
        if !isDemo {
            if loginItem.isOn { loginItem.set(false) }
            if let name = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: name) }
        }
        checkup = []
        failedAccounts = []
        keeperProblem = nil
        openBriefID = nil
        phase = .notAsked
        openSetup()
    }

    func setDone(_ isDone: Bool, for mail: MailWithDeadline) {
        setDone(isDone, mails: [mail.item])
    }

    func setDone(_ isDone: Bool, mails: [MailItem]) {
        let ids = mails.compactMap(\.id)
        let date = isDone ? clock.now() : nil
        save { try await $0.setDone(ids, at: date) }
    }

    func newDeadline() {
        let tomorrow = clock.calendar.date(byAdding: .day, value: 1, to: clock.now()) ?? clock.now()
        show(.deadlines)
        deadlineDraft = DeadlineDraft(date: DueMoment(day: tomorrow, calendar: clock.calendar).at(hour: 9, minute: 0).latest(in: clock.calendar))
    }

    func editDeadline(_ mail: MailWithDeadline) {
        guard let moment = mail.deadline?.moment else { return }
        let date = (moment.hasTime ? moment : moment.at(hour: 9, minute: 0)).latest(in: clock.calendar)
        show(.deadlines)
        deadlineDraft = DeadlineDraft(itemID: mail.item.id, title: mail.item.subject, date: date, hasTime: moment.hasTime)
    }

    func save(_ draft: DeadlineDraft) {
        let title = draft.trimmedTitle
        guard !title.isEmpty else { return }
        let moment = draft.moment(in: clock.calendar)
        let date = clock.now()
        save { store in
            if let id = draft.itemID {
                try await store.changeDeadline(id, title: title, due: moment, at: date)
            } else {
                try await store.addDeadline(title, due: moment, at: date)
            }
        }
    }

    func deleteDeadline(_ mail: MailWithDeadline) {
        guard let id = mail.item.id else { return }
        save { try await $0.deleteDeadline(id) }
    }

    func makeArchive() -> BriefArchive {
        let items = snapshot.visible.map(\.item) + snapshot.skipped
        return BriefArchive(briefs, subjects: Dictionary(items.map { ($0.messageID, $0.subject) }, uniquingKeysWith: { first, _ in first }))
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
        preferences.isMarkedTeacher(address)
    }

    func setRole(_ role: SchoolRole) {
        changePreferences { $0.role = role }
    }

    func setAudience(_ audience: DomainAudience, of domain: String) {
        changePreferences { $0.domainAudiences[domain] = audience }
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
