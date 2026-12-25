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

    let isDemo: Bool
    private let store: BellStore?
    private let refresher: MailRefresher?
    private let summaries: SummaryService
    private let clock: BellClock
    private var snapshot = MailSnapshot()
    private var tasks: [Task<Void, Never>] = []

    private static let historyDays = 90
    private static let freshFor: TimeInterval = 5 * 60

    init(store: BellStore?, provider: any MailProvider, summaries: SummaryService, clock: BellClock = BellClock(), isDemo: Bool = false) {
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
        let model = BellModel(store: try? BellStore(folder: folder), provider: AppleMailProvider(), summaries: SummaryService())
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
            if let oldest = clock.calendar.date(byAdding: .day, value: -Self.historyDays, to: clock.now()) {
                try? await store.prune(olderThan: oldest)
            }
            if let schoolDomain { try? await store.updatePreferences { $0.schoolDomains = [schoolDomain] } }
            await self?.refresh()
        })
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
    }

    private func rebuildBoard() {
        board = MailBoard(snapshot, now: now, calendar: clock.calendar)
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
        guard phase == .ready, let lastUpdated, now.timeIntervalSince(lastUpdated) < Self.freshFor else {
            Task { await refresh() }
            return
        }
    }

    func refresh(asking: Bool = false) async {
        guard let refresher, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        failedAccounts = []
        switch await refresher.refresh(asking: asking) {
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

    func canOpen(_ item: MailItem) -> Bool {
        !isDemo && item.messageID.contains("@")
    }

    func open(_ item: MailItem) {
        let identifier = item.messageID.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
        guard let encoded = "<\(identifier)>".addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "message://\(encoded)") else { return }
        NSWorkspace.shared.open(url)
    }

    func openMailApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openAutomationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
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
