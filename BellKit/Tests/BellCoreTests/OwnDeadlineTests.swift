import BellGlance
import Foundation
import Testing
@testable import BellCore

private let istanbul: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
    return calendar
}()

private func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    istanbul.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func desk(_ store: BellStore, at date: Date) -> BriefDesk {
    BriefDesk(store: store, clock: .fixed(date, calendar: istanbul))
}

struct OwnDeadlineTests {
    private let friday = DueMoment(year: 2026, month: 12, day: 25)

    private func store() async throws -> BellStore {
        let store = try BellStore()
        _ = try await store.mergeAccounts([MailAccount(id: "a", name: "A", addresses: ["deniz@home.example"])])
        try await store.finishReading(account: "a", at: time(21, 12), failed: false)
        return store
    }

    @Test func appearsInTheBriefsButNeverAsMail() async throws {
        let store = try await store()
        try await store.addDeadline("Math worksheet", due: friday, at: time(24, 15))
        #expect(try await desk(store, at: time(24, 16, 30)).publish(BriefOccurrence(kind: .afterSchool, date: time(24, 16, 30))) == nil)
        let evening = try await desk(store, at: time(24, 20, 30)).publish(BriefOccurrence(kind: .evening, date: time(24, 20, 30)))
        #expect(evening?.lines == ["Math worksheet"])
        #expect(evening?.newMailCount == 0 && evening?.dueCount == 1)
        let snapshot = try store.snapshot()
        #expect(snapshot.briefs.first?.content.sections.map(\.topic) == [.dueTomorrow])
        let board = MailBoard(snapshot, now: time(24, 21), calendar: istanbul)
        #expect(board.dueSoon.count == 1 && board.important.isEmpty)
        let glance = try #require(Glance(snapshot, now: time(24, 21), calendar: istanbul, language: "en"))
        #expect(glance.dues.count == 1 && glance.importantMail.isEmpty)
        #expect(glance.dues.first?.title == nil)
    }

    @Test func alertsLaterButNotRightAfterAdding() async throws {
        let store = try await store()
        try await store.addDeadline("Essay", due: friday.at(hour: 9, minute: 0), at: time(24, 11))
        #expect(try desk(store, at: time(24, 12)).deadlineNotice() == nil)
        #expect(try desk(store, at: time(24, 14)).deadlineNotice()?.lines == ["Essay"])
    }

    @Test func movingADeadlineOffersTheReminderAgain() async throws {
        let store = try await store()
        try await store.addDeadline("Essay", due: friday, at: time(21, 12))
        let first = try #require(try store.snapshot().visible.first)
        let id = try #require(first.deadline?.id)
        try await store.markInReminders(id, identifier: "r", at: time(21, 12))
        try await store.markNotified([id], at: time(21, 12))
        try await store.changeDeadline(first.id, title: "Long essay", due: friday, at: time(21, 13))
        #expect(try store.snapshot().visible.first?.item.subject == "Long essay")
        #expect(try store.snapshot().visible.first?.deadline?.reminderAddedAt != nil)
        try await store.changeDeadline(first.id, title: "Long essay", due: DueMoment(year: 2026, month: 12, day: 28), at: time(21, 14))
        let moved = try #require(try store.snapshot().visible.first?.deadline)
        #expect(moved.day == 28 && moved.reminderID == "r" && moved.reminderAddedAt == nil && moved.notifiedAt == nil)
    }

    @Test func onlyOwnDeadlinesCanBeChangedOrDeleted() async throws {
        let store = try await store()
        let mail = MailItem(
            messageID: "1@x.example", accountID: "a", libraryID: 1, threadKey: "1", senderName: "Ana", senderAddress: "ana@x.example",
            subject: "Hello", receivedAt: time(21, 12), kind: .person, verdict: .important, reason: .directPerson, stage: .ready
        )
        try await store.saveNew([mail], account: "a")
        try await store.addDeadline("Essay", due: friday, at: time(21, 12))
        for shown in try store.snapshot().visible {
            try await store.changeDeadline(shown.id, title: "Changed", due: friday, at: time(21, 13))
            try await store.deleteDeadline(shown.id)
        }
        #expect(try store.snapshot().visible.map(\.item.subject) == ["Hello"])
    }

    @Test func staysUntilItsDateHasPassed() async throws {
        let store = try await store()
        try await store.addDeadline("Far away", due: DueMoment(year: 2027, month: 6, day: 1), at: time(1, 12))
        try await store.addDeadline("Long gone", due: DueMoment(year: 2026, month: 12, day: 2), at: time(1, 12))
        try await store.prune(olderThan: time(20, 12))
        #expect(try store.snapshot().visible.map(\.item.subject) == ["Far away"])
    }

    @Test func missedOnesCanStillBeFound() async throws {
        let store = try await store()
        try await store.addDeadline("Late", due: DueMoment(year: 2026, month: 12, day: 10), at: time(1, 12))
        try await store.addDeadline("Current", due: friday, at: time(1, 12))
        let visible = try store.snapshot().visible
        #expect(visible.openDeadlines(now: time(21, 12), calendar: istanbul).map(\.item.subject) == ["Current"])
        #expect(visible.missedOwnDeadlines(now: time(21, 12), calendar: istanbul).map(\.item.subject) == ["Late"])
    }

    @Test func changingSettingsLeavesThemAlone() async throws {
        let store = try await store()
        try await store.addDeadline("Essay", due: friday, at: time(21, 12))
        let before = try store.snapshot().visible
        try await store.updatePreferences { $0.schoolDomains = ["x.example"]; $0.role = .teacher; $0.newAssignmentAlerts = false }
        try await store.addRule(MailRule(action: .never, scope: .domain, value: "x.example", createdAt: time(21, 12)))
        _ = try await store.mergeAccounts([])
        #expect(try store.snapshot().visible == before)
        #expect(try await store.pendingItems().isEmpty)
    }
}

struct BriefArchiveTests {
    private func entry(_ id: Int64, _ sender: String, _ text: String, subject: String? = nil, dueText: String? = nil) -> BriefEntry {
        BriefEntry(id: id, messageID: "\(id)@x.example", sender: sender, text: text, subject: subject, dueText: dueText)
    }

    private func brief(_ kind: BriefKind, _ date: Date, _ entries: [BriefEntry]) -> Brief {
        Brief(kind: kind, scheduledAt: date, createdAt: date, content: BriefContent(sections: [BriefSection(topic: .newMail, entries: entries)], isMailMissing: false, failedAccounts: []))
    }

    private var archive: BriefArchive {
        BriefArchive([
            brief(.morning, time(21, 7), [entry(1, "Selin Aksoy", "I\u{015F}\u{0131}k deneyi raporu yar\u{0131}na.", subject: "Deney raporu")]),
            brief(.evening, time(21, 20), [entry(1, "Selin Aksoy", "I\u{015F}\u{0131}k deneyi raporu yar\u{0131}na."), entry(2, "Tom Hale", "Bring your card.", dueText: "Friday")])
        ], subjects: ["1@x.example": "Deney raporu", "2@x.example": "Museum"])
    }

    @Test func findsSendersSubjectsAndSummaries() {
        #expect(archive.matches(for: "aksoy").map(\.id) == [1])
        #expect(archive.matches(for: "museum").map(\.id) == [2])
        #expect(archive.matches(for: "card").map(\.id) == [2])
        #expect(archive.matches(for: "friday").map(\.id) == [2])
    }

    @Test func ignoresCaseAccentsAndOrder() {
        #expect(archive.matches(for: "ISIK").map(\.id) == [1])
        #expect(archive.matches(for: "  raporu selin ").map(\.id) == [1])
        #expect(archive.matches(for: "selin museum").isEmpty)
        #expect(archive.matches(for: "   ").isEmpty)
    }

    @Test func showsAMailOnceFromItsNewestBrief() {
        #expect(archive.matches(for: "selin").map(\.kind) == [.evening])
    }

    @Test func readsBriefsFromVersionOne() throws {
        let old = #"{"id":1,"messageID":"1@x","sender":"Ana","text":"Hello"}"#
        #expect(try JSONDecoder().decode(BriefEntry.self, from: Data(old.utf8)).subject == nil)
    }

    @Test func staysFastWithManyBriefs() {
        let briefs = (0..<400).map { day in
            brief(.morning, time(1, 7).addingTimeInterval(Double(day) * 3600), (0..<10).map { entry(Int64(day * 10 + $0), "Sender \($0)", String(repeating: "A sentence about the lab report. ", count: 4)) })
        }
        let archive = BriefArchive(briefs)
        let clock = ContinuousClock()
        #expect(clock.measure { _ = archive.matches(for: "missing words") } < .milliseconds(300))
    }
}
