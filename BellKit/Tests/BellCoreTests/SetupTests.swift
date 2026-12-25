import BellGlance
import Foundation
import Testing
@testable import BellCore

struct SetupTests {
    private func filledStore(_ store: BellStore) async throws {
        _ = try await store.mergeAccounts([MailAccount(id: "a", name: "Hidden School", addresses: ["deniz@hidden.example"])])
        try await store.finishReading(account: "a", at: Date(timeIntervalSince1970: 1000), failed: false)
        let item = MailItem(
            messageID: "1@hidden.example", accountID: "a", libraryID: 1, threadKey: "hidden thread", senderName: "Hidden Person", senderAddress: "person@hidden.example",
            subject: "Hidden subject", receivedAt: Date(timeIntervalSince1970: 900), kind: .person, verdict: .important, reason: .directPerson, stage: .pending
        )
        try await store.saveNew([item], account: "a")
        let saved = try #require(try await store.pendingItems().first)
        try await store.finish(saved, deadline: (DueMoment(year: 2026, month: 12, day: 21), "hidden date"))
        try await store.addRule(MailRule(action: .always, scope: .sender, value: "other@hidden.example", createdAt: .now))
        try await store.updatePreferences { $0.schoolDomains = ["hidden.example"] }
        try await store.updateSetup { $0.step = .extras; $0.isMailConnected = true }
        try await BriefDesk(store: store, clock: .fixed(Date(timeIntervalSince1970: 1000), calendar: .current)).publishFirstBrief()
    }

    @Test func remembersWhereSetupStopped() async throws {
        let store = try BellStore()
        #expect(try store.snapshot().setup == SetupProgress())
        try await store.updateSetup { $0.step = .firstBrief }
        #expect(try store.snapshot().setup.step == .firstBrief)
    }

    @Test func stepsFollowEachOther() {
        #expect(SetupStep.welcome.previous == nil && SetupStep.welcome.next == .mail)
        #expect(SetupStep.extras.next == nil && SetupStep.extras.previous == .firstBrief)
    }

    @Test func marksComeFromFacts() {
        let nothing = SetupFacts(isMailRead: false, hasBrief: false, areNotificationsAllowed: false, opensAtLogin: false)
        #expect(SetupStep.allCases.allSatisfy { !nothing.isDone($0) })
        let some = SetupFacts(isMailRead: true, hasBrief: false, areNotificationsAllowed: true, opensAtLogin: false)
        #expect(SetupStep.allCases.filter(some.isDone) == [.mail])
        let all = SetupFacts(isMailRead: true, hasBrief: true, areNotificationsAllowed: true, opensAtLogin: true)
        #expect(SetupStep.allCases.filter(all.isDone) == [.mail, .firstBrief, .extras])
    }

    @Test func diagnosticsHoldNoContent() async throws {
        let store = try BellStore()
        try await filledStore(store)
        let report = Diagnostics.report(try store.snapshot(), facts: [("App", "0.1")], now: Date(timeIntervalSince1970: 1600))
        #expect(!report.localizedCaseInsensitiveContains("hidden") && !report.contains("@"))
        #expect(report.contains("Messages read: 1") && report.contains("Last read: 10 minutes ago") && report.contains("App: 0.1"))
    }

    @Test func deletingEverythingLeavesNothingInTheFiles() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try BellStore(folder: folder)
        try await filledStore(store)
        func filesMention(_ text: String) throws -> Bool {
            try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .contains { try Data(contentsOf: $0).range(of: Data(text.utf8)) != nil }
        }
        #expect(try filesMention("Hidden subject"))
        try await store.deleteEverything()
        #expect(try store.snapshot() == MailSnapshot())
        for text in ["Hidden", "hidden.example", "hidden date"] { #expect(try !filesMention(text)) }
        #expect(await store.isSound())
    }

    @Test func widgetGetsNoMailTextUnlessAllowed() async throws {
        let store = try BellStore()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1000)
        #expect(Glance(try store.snapshot(), now: now, calendar: calendar, language: "en") == nil)
        try await filledStore(store)
        let hidden = try #require(Glance(try store.snapshot(), now: now, calendar: calendar, language: "tr"))
        #expect(hidden.dues == [Glance.Due(year: 2026, month: 12, day: 21)])
        #expect(hidden.importantMail == [Date(timeIntervalSince1970: 900)] && hidden.updatedAt == now && hidden.language == "tr")
        #expect(!String(decoding: try JSONEncoder().encode(hidden), as: UTF8.self).localizedCaseInsensitiveContains("hidden"))
        try await store.updateBriefPreferences(at: now) { $0.showsContentInWidget = true }
        #expect(Glance(try store.snapshot(), now: now, calendar: calendar, language: "en")?.dues.first?.title == "Hidden subject")
        try await store.deleteEverything()
        #expect(Glance(try store.snapshot(), now: now, calendar: calendar, language: "en") == nil)
    }
}
