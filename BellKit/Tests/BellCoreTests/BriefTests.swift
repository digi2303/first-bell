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

struct ScheduleTests {
    private let schedule = BriefSchedule(BriefPreferences(), calendar: istanbul)

    @Test func publishesOnlyTheLatestMissedBrief() {
        #expect(schedule.due(at: time(21, 21), lastBrief: time(20, 20, 30))?.kind == .evening)
        #expect(schedule.due(at: time(21, 12), lastBrief: time(20, 20, 30))?.kind == .morning)
        #expect(schedule.due(at: time(21, 21), lastBrief: time(21, 20, 30)) == nil)
        #expect(schedule.due(at: time(22, 1), lastBrief: nil) == nil)
    }

    @Test func leavesOutBriefsThatAreOff() {
        var preferences = BriefPreferences()
        preferences.evening.isOn = false
        let schedule = BriefSchedule(preferences, calendar: istanbul)
        #expect(schedule.due(at: time(21, 21), lastBrief: time(21, 7, 15))?.kind == .afterSchool)
        #expect(schedule.next(after: time(21, 17))?.date == time(22, 7, 15))
    }

    @Test func staysQuietAboutTimesBeforeTheFirstStart() {
        var preferences = BriefPreferences()
        preferences.activeSince = time(21, 18)
        let schedule = BriefSchedule(preferences, calendar: istanbul)
        #expect(schedule.due(at: time(21, 19), lastBrief: nil) == nil)
        #expect(schedule.due(at: time(21, 20, 30), lastBrief: nil)?.kind == .evening)
    }

    @Test func keepsTheClockTimeWhenSummerTimeStarts() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let before = berlin.date(from: DateComponents(year: 2027, month: 3, day: 27, hour: 22))!
        let next = BriefSchedule(BriefPreferences(), calendar: berlin).next(after: before)
        #expect(next.map { berlin.dateComponents([.day, .hour, .minute], from: $0.date) } == DateComponents(day: 28, hour: 7, minute: 15))
    }

    @Test func waitsForTheRefreshOrTheBrief() {
        let plan = RefreshPlan(isSavingPower: false)
        #expect(plan.wait(from: time(21, 12), lastRefresh: time(21, 12), nextBrief: time(21, 16, 30)) == 1800)
        #expect(plan.wait(from: time(21, 16, 20), lastRefresh: time(21, 16, 20), nextBrief: time(21, 16, 30)) == 600)
        #expect(plan.wait(from: time(21, 14), lastRefresh: time(21, 12), nextBrief: nil) == 5)
        #expect(RefreshPlan(isSavingPower: true).wait(from: time(21, 12), lastRefresh: time(21, 12), nextBrief: nil) == 3600)
        #expect(plan.isRefreshDue(at: time(21, 12), lastRefresh: time(21, 13)))
        #expect(!plan.isRefreshDue(at: time(21, 12, 20), lastRefresh: time(21, 12)))
    }
}

struct RecapScheduleTests {
    private let schedule = BriefSchedule(BriefPreferences(), calendar: istanbul)

    @Test func comesOnSundayEvening() {
        #expect(schedule.dueRecap(at: time(20, 20, 29), lastRecap: time(13, 20, 30)) == nil)
        #expect(schedule.dueRecap(at: time(20, 20, 30), lastRecap: time(13, 20, 30)) == time(20, 20, 30))
        #expect(schedule.dueRecap(at: time(20, 21), lastRecap: time(20, 20, 30)) == nil)
    }

    @Test func waitsForASleepingMacButNotForDays() {
        #expect(schedule.dueRecap(at: time(21, 8), lastRecap: nil) == time(20, 20, 30))
        #expect(schedule.dueRecap(at: time(23, 8), lastRecap: nil) == nil)
    }

    @Test func canBeOffOrHaveItsOwnTime() {
        var preferences = BriefPreferences()
        preferences.weeklyRecap = BriefTime(hour: 18, minute: 0)
        #expect(BriefSchedule(preferences, calendar: istanbul).nextMoment(after: time(20, 17)) == time(20, 18))
        preferences.weeklyRecap.isOn = false
        let off = BriefSchedule(preferences, calendar: istanbul)
        #expect(off.dueRecap(at: time(20, 21), lastRecap: nil) == nil)
        #expect(off.nextMoment(after: time(20, 17)) == time(20, 20, 30))
    }
}

struct BriefDeskTests {
    private let store: BellStore

    init() async throws {
        store = try BellStore()
        _ = try await store.mergeAccounts([MailAccount(id: "a", name: "School", addresses: [])])
        try await store.finishReading(account: "a", at: time(20, 12), failed: false)
    }

    private func desk(_ now: Date) -> BriefDesk { BriefDesk(store: store, clock: .fixed(now, calendar: istanbul)) }

    private func add(_ id: Int, at date: Date, verdict: Verdict = .important, kind: MailKind = .person, due: DueMoment? = nil) async throws {
        let item = MailItem(
            messageID: "\(id)@x", accountID: "a", libraryID: id, threadKey: "\(id)", senderName: "Ana", senderAddress: "ana@x.example",
            subject: "Mail \(id)", receivedAt: date, kind: kind, verdict: verdict, reason: .directPerson, stage: .pending
        )
        try await store.saveNew([item], account: "a")
        let saved = try #require(try await store.pendingItems().first { $0.libraryID == id })
        try await store.finish(saved, deadline: due.map { ($0, "then") })
    }

    private func publish(_ kind: BriefKind, at date: Date) async throws -> BriefNotice? {
        try await desk(date).publish(BriefOccurrence(kind: kind, date: date))
    }

    private var topics: [BriefSection.Topic] {
        get throws { try store.snapshot().briefs.first?.content.sections.map(\.topic) ?? [] }
    }

    @Test func morningShowsDueTodayFirst() async throws {
        try await add(1, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 21))
        try await add(2, at: time(20, 22))
        let notice = try #require(try await publish(.morning, at: time(21, 7, 15)))
        #expect(try topics == [.dueToday, .newMail])
        #expect(notice.newMailCount == 2 && notice.dueCount == 1)
        #expect(notice.lines == ["Ana: Mail 1", "Ana: Mail 2"])
    }

    @Test func aBriefWithNothingNewStaysSilent() async throws {
        try await add(1, at: time(20, 18))
        #expect(try await publish(.evening, at: time(20, 20, 30)) != nil)
        #expect(try await publish(.morning, at: time(21, 7, 15)) == nil)
        #expect(try store.snapshot().briefs.count == 2)
        #expect(try store.snapshot().briefs.first?.content.isEmpty == true)
    }

    @Test func skippedAndMaybeMailDoNotNotify() async throws {
        try await add(1, at: time(20, 18), verdict: .maybe)
        try await add(2, at: time(20, 19), verdict: .security)
        #expect(try await publish(.evening, at: time(20, 20, 30)) == nil)
        #expect(try topics == [.security])
    }

    @Test func afterSchoolPutsAssignmentsFirst() async throws {
        try await add(1, at: time(21, 9))
        try await add(2, at: time(21, 10), kind: .newAssignment)
        _ = try await publish(.afterSchool, at: time(21, 16, 30))
        #expect(try topics == [.newAssignments, .newMail])
    }

    @Test func aDeadlineIsNotAnnouncedTwice() async throws {
        try await add(1, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 21))
        let notice = try #require(try await publish(.evening, at: time(20, 20, 30)))
        try await store.markNotified(notice.deadlineIDs, at: time(20, 20, 30))
        #expect(try desk(time(21, 12)).deadlineNotice() == nil)
        #expect(try await publish(.morning, at: time(21, 7, 15)) == nil)
    }

    @Test func aFarDeadlineInABriefIsStillAnnouncedLater() async throws {
        try await add(1, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 24))
        let notice = try #require(try await publish(.evening, at: time(20, 20, 30)))
        #expect(notice.deadlineIDs.isEmpty)
        #expect(try await publish(.evening, at: time(23, 20, 30))?.dueCount == 1)
    }

    @Test func combinesDeadlinesOfTheNextDay() async throws {
        try await add(1, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 21, hour: 12, minute: 0))
        try await add(2, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 21, hour: 13, minute: 0))
        try await add(3, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 25))
        #expect(try desk(time(20, 14)).deadlineNotice()?.lines == ["Ana: Mail 1", "Ana: Mail 2"])
        #expect(try desk(time(20, 20)).deadlineNotice() == nil)
        #expect(try desk(time(20, 23)).deadlineNotice() == nil)
        try await store.updateBriefPreferences(at: time(20, 14)) { $0.deadlineAlerts = false }
        #expect(try desk(time(20, 14)).deadlineNotice() == nil)
    }

    @Test func aDeadlineBeforeTheNextBriefDoesNotWait() async throws {
        try await add(1, at: time(20, 18), due: DueMoment(year: 2026, month: 12, day: 21, hour: 20, minute: 15))
        #expect(try desk(time(21, 20)).deadlineNotice()?.deadlineIDs.count == 1)
    }

    @Test func openDeadlinesStayForTwoDays() async throws {
        try await add(1, at: time(10, 9), due: DueMoment(year: 2026, month: 12, day: 20))
        let snapshot = try store.snapshot()
        #expect(MailBoard(snapshot, now: time(22, 12), calendar: istanbul).dueSoon.count == 1)
        #expect(MailBoard(snapshot, now: time(23, 12), calendar: istanbul).dueSoon.isEmpty)
    }

    @Test func aChangedDateKeepsTheReminder() async throws {
        try await add(1, at: time(20, 9), due: DueMoment(year: 2026, month: 12, day: 22))
        let old = try #require(try store.snapshot().visible.first?.deadline?.id)
        try await store.markInReminders(old, identifier: "R", at: time(20, 10))
        try await store.markInCalendar(old, at: time(20, 10))
        let item = MailItem(
            messageID: "2@x", accountID: "a", libraryID: 2, threadKey: "1", senderName: "Ana", senderAddress: "ana@x.example",
            subject: "New date", receivedAt: time(20, 11), kind: .person, verdict: .important, reason: .directPerson, stage: .pending
        )
        try await store.saveNew([item], account: "a")
        let saved = try #require(try await store.pendingItems().first)
        try await store.finish(saved, deadline: (DueMoment(year: 2026, month: 12, day: 23), "Wednesday"))
        let deadline = try #require(try store.snapshot().visible.compactMap(\.deadline).first { $0.day == 23 })
        #expect(deadline.reminderID == "R" && deadline.reminderAddedAt == nil && deadline.calendarAddedAt == nil)
    }

    @Test func saysWhenMailIsMissing() async throws {
        _ = try await desk(time(20, 20, 30)).publish(BriefOccurrence(kind: .evening, date: time(20, 20, 30)), isMailMissing: true, failedAccounts: ["School"])
        #expect(try store.snapshot().briefs.first?.content.isMailMissing == true)
        #expect(try desk(time(20, 21)).dueBrief() == nil)
        #expect(try desk(time(21, 8)).dueBrief()?.kind == .morning)
    }

    @Test func doneMailLeavesTheListAndTheBrief() async throws {
        try await add(1, at: time(21, 7))
        try await add(2, at: time(21, 6), verdict: .maybe)
        try await add(3, at: time(21, 5), verdict: .security)
        try await add(4, at: time(21, 4))
        let ids = try store.snapshot().visible.filter { $0.item.libraryID < 4 }.map(\.id)
        try await store.setDone(ids, at: time(21, 8))
        let snapshot = try store.snapshot()
        let board = MailBoard(snapshot, now: time(21, 9), calendar: istanbul)
        #expect(board.important.map(\.item.libraryID) == [4])
        #expect(board.maybe.isEmpty && board.security.isEmpty)
        #expect(board.done.map(\.item.libraryID) == [1, 2, 3])
        #expect(Glance(snapshot, now: time(21, 9), calendar: istanbul, language: "en")?.importantMail == [time(21, 4)])
        #expect(try await publish(.morning, at: time(21, 9))?.newMailCount == 1)
        #expect(try topics == [.newMail])
        try await store.setDone(ids, at: nil)
        #expect(MailBoard(try store.snapshot(), now: time(21, 9), calendar: istanbul).done.isEmpty)
    }

    @Test func completedMailDisappearsAfterTheChosenTime() async throws {
        try await add(1, at: time(10, 7))
        try await add(2, at: time(11, 7), due: DueMoment(year: 2026, month: 12, day: 12))
        try await store.addDeadline("Essay", due: DueMoment(year: 2026, month: 12, day: 13), at: time(11, 8))
        let all = try store.snapshot().visible
        let first = try #require(all.first { $0.item.libraryID == 1 }?.id)
        try await store.setDone([first], at: time(11, 9))
        try await store.setDone(all.map(\.id).filter { $0 != first }, at: time(12, 9))
        func completed(_ now: Date) throws -> Int { MailBoard(try store.snapshot(), now: now, calendar: istanbul).done.count }
        #expect(MailBoard(try store.snapshot(), now: time(18, 8), calendar: istanbul).done.last?.id == first)
        #expect(try completed(time(18, 8)) == 3)
        #expect(try completed(time(18, 10)) == 2)
        #expect(try completed(time(19, 10)) == 0)
        try await store.updateBriefPreferences(at: time(19, 10)) { $0.doneDays = 14 }
        #expect(try completed(time(19, 10)) == 3)
        try await store.updateBriefPreferences(at: time(19, 10)) { $0.doneDays = 3 }
        #expect(try completed(time(15, 10)) == 0)
        #expect(MailBoard(try store.snapshot(), now: time(19, 10), calendar: istanbul).isEmpty)
    }

    @Test func recapLooksBackAtTheWeek() async throws {
        try await add(1, at: time(15, 9), due: DueMoment(year: 2026, month: 12, day: 17))
        try await add(2, at: time(16, 9), due: DueMoment(year: 2026, month: 12, day: 16))
        try await add(3, at: time(17, 9), due: DueMoment(year: 2026, month: 12, day: 28))
        try await add(4, at: time(18, 9))
        try await add(5, at: time(5, 9))
        try await add(6, at: time(19, 9), verdict: .maybe)
        let finished = try #require(try store.snapshot().visible.first { $0.item.libraryID == 1 }?.id)
        try await store.setDone([finished], at: time(17, 8))
        try await desk(time(20, 20, 30)).publishRecap(time(20, 20, 30))
        let recap = try #require(try store.snapshot().briefs.first)
        #expect(recap.kind == .weeklyRecap)
        #expect(recap.content.sections.map(\.topic) == [.finished, .openItems, .weekMail])
        #expect(recap.content.sections.map { $0.entries.map(\.text) } == [["Mail 1"], ["Mail 2", "Mail 3"], ["Mail 4"]])
    }

    @Test func recapSaysHowMuchItLeavesOut() async throws {
        for id in 1...13 { try await add(id, at: time(18, id)) }
        try await desk(time(20, 20, 30)).publishRecap(time(20, 20, 30))
        let section = try #require(try store.snapshot().briefs.first?.content.sections.first)
        #expect(section.entries.count == 10 && section.moreCount == 3)
    }

    @Test func recapDoesNotReplaceTheEveningBrief() async throws {
        try await add(1, at: time(20, 18))
        let desk = desk(time(20, 20, 30))
        #expect(try desk.dueRecap() == time(20, 20, 30))
        try await desk.publishRecap(time(20, 20, 30))
        #expect(try desk.dueRecap() == nil)
        #expect(try desk.dueBrief()?.kind == .evening)
        #expect(try await publish(.evening, at: time(20, 20, 30))?.newMailCount == 1)
    }

    @Test func theFirstBriefIsBuiltOnce() async throws {
        try await add(1, at: time(20, 8))
        try await desk(time(20, 10)).publishFirstBrief()
        try await desk(time(20, 11)).publishFirstBrief()
        #expect(try store.snapshot().briefs.map(\.kind) == [.morning])
        #expect(try topics == [.newMail])
    }
}
