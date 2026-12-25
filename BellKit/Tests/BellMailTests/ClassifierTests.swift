import BellCore
import BellSummary
import Foundation
import Testing
@testable import BellMail

struct MailFixture: Decodable, Sendable, CustomTestStringConvertible {
    let id, language, sender, subject, body, headers: String
    let verdict: Verdict
    let kind: MailKind
    let deadline: [FixtureValue]?

    var testDescription: String { id }

    var input: ClassifierInput {
        let parsed = MailAddress.parse(sender)
        return ClassifierInput(senderName: parsed.name, senderAddress: parsed.address, subject: subject, headers: MailHeaders(headers), body: body)
    }

    var expectedDeadline: DueMoment? {
        guard let deadline, case .text(let day) = deadline[0] else { return nil }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var moment = DueMoment(year: parts[0], month: parts[1], day: parts[2])
        if case .number(let hour) = deadline[1], case .number(let minute) = deadline[2] { moment = moment.at(hour: hour, minute: minute) }
        return moment
    }

    static let all: [MailFixture] = {
        guard let url = Bundle.module.url(forResource: "mails", withExtension: "json"), let data = try? Data(contentsOf: url),
              let mails = try? JSONDecoder().decode([MailFixture].self, from: data) else { fatalError("Fixtures are missing") }
        return mails
    }()

    static func named(_ id: String) -> MailFixture { all.first { $0.id == id }! }
}

enum FixtureValue: Decodable, Sendable {
    case text(String)
    case number(Int)
    case nothing

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .nothing } else if let number = try? container.decode(Int.self) { self = .number(number) } else { self = .text(try container.decode(String.self)) }
    }
}

let istanbul: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
    return calendar
}()

func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9, _ minute: Int = 0) -> Date {
    istanbul.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

let monday = moment(2026, 12, 21)

func makeClassifier(rules: [MailRule] = [], change: (inout MailPreferences) -> Void = { _ in }) -> MailClassifier {
    var preferences = MailPreferences()
    preferences.schoolDomains = ["lakeside.example"]
    change(&preferences)
    return MailClassifier(preferences: preferences, rules: rules, ownAddresses: ["deniz@students.lakeside.example"])
}

struct ClassifierTests {
    @Test(arguments: MailFixture.all)
    func classifiesFixtures(mail: MailFixture) {
        let decision = makeClassifier().classify(mail.input)
        #expect(decision.verdict == mail.verdict)
        #expect(decision.kind == mail.kind)
    }

    @Test(arguments: MailFixture.all.filter { $0.kind == .submissionReceipt })
    func receiptsAreSkippedEvenFromASchoolAddress(mail: MailFixture) {
        var input = mail.input
        input.senderAddress = "no-reply@lakeside.example"
        let decision = makeClassifier().classify(input)
        #expect(decision.verdict == .skipped)
        #expect(decision.reason == .receipt)
    }

    @Test func receiptsAskForTheBodyToFindComments() {
        var input = MailFixture.named("receipt-with-comment-en").input
        input.body = nil
        let decision = makeClassifier().classify(input)
        #expect(decision.verdict == .skipped)
        #expect(decision.needsBody)
    }

    @Test func alertsHaveTheirOwnSwitch() {
        let classifier = makeClassifier { $0.newAssignmentAlerts = false }
        #expect(classifier.classify(MailFixture.named("assignment-tr").input).reason == .alertSwitchedOff)
        #expect(classifier.classify(MailFixture.named("returned-tr").input).verdict == .important)
    }

    @Test func ownRulesWin() {
        let receipt = MailFixture.named("receipt-teacher-en").input
        let always = MailRule(action: .always, scope: .kind, value: MailKind.submissionReceipt.rawValue, createdAt: monday)
        #expect(makeClassifier(rules: [always]).classify(receipt).verdict == .important)
        let friend = MailFixture.named("person-en").input
        let never = MailRule(action: .never, scope: .domain, value: "mail.example", createdAt: monday)
        #expect(makeClassifier(rules: [never]).classify(friend).verdict == .skipped)
        let exception = MailRule(action: .always, scope: .sender, value: "Ana.Silva@mail.example", createdAt: monday)
        #expect(makeClassifier(rules: [never, exception]).classify(friend).verdict == .important)
    }

    @Test func markedTeachersAreImportantWithoutASchoolDomain() {
        var input = MailFixture.named("order-en").input
        input.senderAddress = "info@tutor.example"
        #expect(makeClassifier().classify(input).verdict == .maybe)
        let decision = makeClassifier { $0.teacherAddresses = ["info@tutor.example"] }.classify(input)
        #expect(decision.reason == .markedTeacher)
    }

    @Test func sharedAddressesArePeopleOnlyAtTheSchool() {
        var input = MailFixture.named("person-en").input
        input.senderAddress = "office@lakeside.example"
        #expect(makeClassifier().classify(input).verdict == .important)
        input.senderAddress = "desk@library.example"
        #expect(makeClassifier().classify(input).verdict == .maybe)
    }

    @Test func suggestsSchoolDomainsFromAccounts() {
        let accounts = [
            MailAccount(id: "1", name: "A", addresses: ["a@gmail.com", "a@students.lakeside.k12.tr"]),
            MailAccount(id: "2", name: "B", addresses: ["b@uni.edu.tr", "b@company.example"])
        ]
        #expect(PatternLibrary.bundled.suggestedSchoolDomains(for: accounts) == ["lakeside.k12.tr", "students.lakeside.k12.tr", "uni.edu.tr"])
    }

    @Test func suggestsNoDomainThatBelongsToManySchools() {
        let accounts = [MailAccount(id: "1", name: "A", addresses: ["a@lakeside.k12.tr", "a@lakeside.ac.uk", "a@lakeside.edu", "a@school.example"])]
        #expect(PatternLibrary.bundled.suggestedSchoolDomains(for: accounts) == ["lakeside.ac.uk", "lakeside.edu", "lakeside.k12.tr", "school.example"])
    }

    @Test func asksAboutADomainOnlyWhileItMatters() {
        let accounts = [MailAccount(id: "1", name: "A", addresses: ["a@my.lakeside.k12.tr"])]
        func open(_ change: (inout MailPreferences) -> Void) -> [String] {
            var preferences = MailPreferences()
            change(&preferences)
            return PatternLibrary.bundled.openDomainSuggestions(for: accounts, preferences: preferences)
        }
        #expect(open { _ in } == ["lakeside.k12.tr", "my.lakeside.k12.tr"])
        #expect(open { $0.schoolDomains = ["lakeside.k12.tr"] } == [])
        #expect(open { $0.schoolDomains = ["lakeside.k12.tr"]; $0.domainAudiences = ["lakeside.k12.tr": .teachers] } == ["my.lakeside.k12.tr"])
        #expect(open { $0.schoolDomains = ["my.lakeside.k12.tr"]; $0.dismissedDomainSuggestions = ["lakeside.k12.tr"] } == [])
    }

    @Test func domainsTellTeachersAndStudentsApart() {
        func reason(_ address: String, name: String = "Deniz Kaya", _ change: (inout MailPreferences) -> Void) -> VerdictReason {
            var input = MailFixture.named("person-en").input
            input.senderAddress = address
            input.senderName = name
            return makeClassifier(change: change).classify(input).reason
        }
        let split: (inout MailPreferences) -> Void = {
            $0.schoolDomains = ["lakeside.example", "my.lakeside.example"]
            $0.domainAudiences = ["lakeside.example": .teachers, "my.lakeside.example": .students]
        }
        #expect(reason("d@lakeside.example", split) == .schoolStaff)
        #expect(reason("d@my.lakeside.example", name: "Mr. Kaya", split) == .schoolPerson)
        #expect(reason("d@other.lakeside.example", split) == .schoolPerson)
        #expect(reason("d@lakeside.example") { _ in } == .schoolPerson)
    }

    @Test func teacherModeIgnoresMarkedTeachers() {
        var input = MailFixture.named("order-en").input
        input.senderAddress = "info@tutor.example"
        let decision = makeClassifier { $0.teacherAddresses = ["info@tutor.example"]; $0.role = .teacher }.classify(input)
        #expect(decision.reason != .markedTeacher)
    }

    @Test func readsFoldedHeaders() {
        let headers = MailHeaders("To: Deniz <deniz@a.example>,\n\tAna <ana@b.example>\nReferences: <1@x> <2@x>\nPrecedence: bulk")
        #expect(headers.recipients == ["deniz@a.example", "ana@b.example"])
        #expect(headers.threadRoot == "1@x")
        #expect(headers.isBulk)
    }
}

struct DeadlineTests {
    let finder = DeadlineFinder(calendar: istanbul)

    func best(_ text: String, sentAt: Date = monday) -> DateMention? {
        finder.bestWithoutModel(finder.mentions(in: text, sentAt: sentAt))
    }

    @Test(arguments: MailFixture.all.filter { $0.deadline != nil })
    func findsFixtureDeadlines(mail: MailFixture) {
        #expect(best(mail.subject + "\n" + mail.body)?.moment == mail.expectedDeadline)
    }

    @Test(arguments: [
        ("Ödev 28 Aralık'a kadar teslim edilmeli.", DueMoment(year: 2026, month: 12, day: 28), "28 Aralık"),
        ("Son teslim: 28.12.2026", DueMoment(year: 2026, month: 12, day: 28), "28.12.2026"),
        ("Yarın 23:59'a kadar yükleyin.", DueMoment(year: 2026, month: 12, day: 22, hour: 23, minute: 59), "Yarın 23:59"),
        ("Please finish by Friday.", DueMoment(year: 2026, month: 12, day: 25), "Friday"),
        ("Send it by Wednesday, 5 pm.", DueMoment(year: 2026, month: 12, day: 23, hour: 17, minute: 0), "Wednesday, 5 pm"),
        ("Submit it by 5 pm on Thursday.", DueMoment(year: 2026, month: 12, day: 24, hour: 17, minute: 0), "5 pm on Thursday"),
        ("Formu cumaya kadar getirin.", DueMoment(year: 2026, month: 12, day: 25), "cumaya"),
        ("Deadline: January 9th, 2027 at noon", DueMoment(year: 2027, month: 1, day: 9, hour: 12, minute: 0), "January 9th, 2027 at noon"),
        ("Due 2027-01-09", DueMoment(year: 2027, month: 1, day: 9), "2027-01-09"),
        ("En geç 4 Ocak Pazartesi günü saat 17.00'de teslim edin.", DueMoment(year: 2027, month: 1, day: 4, hour: 17, minute: 0), "4 Ocak Pazartesi günü saat 17.00"),
        ("Haftaya cuma gününe kadar gönderin.", DueMoment(year: 2027, month: 1, day: 1), "Haftaya cuma"),
        ("3 gün içinde teslim edin.", DueMoment(year: 2026, month: 12, day: 24), "3 gün içinde"),
        ("Hand it in within 2 days.", DueMoment(year: 2026, month: 12, day: 23), "within 2 days"),
        ("Return the form within two weeks, by email.", DueMoment(year: 2027, month: 1, day: 4), "within two weeks")
    ])
    func readsDates(text: String, expected: DueMoment, original: String) {
        let mention = best(text)
        #expect(mention?.moment == expected)
        #expect(mention?.text == original)
    }

    @Test func neverInventsATime() {
        #expect(best("The essay is due Friday.")?.moment?.hour == nil)
        #expect(best("Ödev cuma günü teslim.")?.moment?.hour == nil)
    }

    @Test func followsAMovedDate() {
        #expect(best("I am moving the report from Wednesday to Friday.")?.moment?.day == 25)
        #expect(best("Ödevin teslim tarihini 28 Aralık'tan 4 Ocak'a erteledim.")?.moment == DueMoment(year: 2027, month: 1, day: 4))
        #expect(best("The form, originally due on Wednesday, must be in by Friday.")?.moment?.day == 25)
        #expect(best("Submit it on Thursday instead of Wednesday.")?.moment?.day == 24)
    }

    @Test func prefersTheDeadlineOverAWish() {
        let mentions = finder.mentions(in: "Yarın 23:59'a kadar yüklememiz lazım, mümkünse bu akşam bitir.", sentAt: monday)
        #expect(finder.options(from: mentions).map(\.text) == ["Yarın 23:59"])
    }

    @Test func keepsUnclearWordsWithoutADate() {
        let next = best("Please hand it in by next Friday.")
        #expect(next?.moment == nil)
        #expect(next?.text == "next Friday")
        #expect(best("Due 03/04/2027 for all groups.")?.moment == nil)
        #expect(best("Due by Monday.")?.moment == nil)
    }

    @Test func ignoresUnrelatedAndPastDates() {
        #expect(best("I am free for a call on Monday.") == nil)
        #expect(best("Soruları olanlar perşembe günü öğle arasında gelebilir.") == nil)
        #expect(best("Ödev geçen cuma teslim edildi.") == nil)
        #expect(best("The form was due on 3 December.") == nil)
        #expect(best("Version 2.10.1 costs 12.50 and room 10/12 may be open.") == nil)
    }

    func event(_ text: String) -> DateMention? {
        let mentions = finder.mentions(in: text, sentAt: monday)
        return finder.event(in: mentions, besides: finder.bestWithoutModel(mentions), sentAt: monday)
    }

    @Test(arguments: [
        ("Cumartesi akşamı doğum günümü kutluyoruz, saat 19.00'da bizde ol.", "Cumartesi \u{2026} saat 19.00", 26),
        ("Yarın 10:00 ile 14:00 arasında bakım nedeniyle sular kesilecektir.", "Yarın 10:00 ile 14:00 arasında", 22),
        ("The bus leaves at 8:15 on Tuesday. Please return the form by Friday.", "8:15 on Tuesday", 22),
        ("We meet on Thursday from 3 pm to 5 pm in the gym.", "Thursday from 3 pm to 5 pm", 24),
        ("The school is closed on Wednesday.", "Wednesday", 23),
        ("Bu akşam maç var.", "Bu akşam", 21)
    ])
    func findsEvents(text: String, expected: String, day: Int) {
        let found = event(text)
        #expect(found?.eventText == expected)
        #expect(found?.moment?.day == day)
        #expect(found?.isRelative == true)
    }

    @Test(arguments: [
        "The shop is closed until Wednesday.", "Dükkan çarşambaya kadar kapalı.", "I am free for a call on Thursday.",
        "Thanks for your help today.", "Please hand it in by Friday.", "Mümkünse yarın bak."
    ])
    func leavesOutDatesThatAreNotEvents(text: String) {
        #expect(event(text) == nil)
    }

    @Test func fullDatesNeedNoSecondDate() {
        #expect(event("The concert is on 14 January at 18:00.")?.isRelative == false)
    }

    @Test func countsFromTheDayTheMailWasSent() {
        #expect(best("Yarın teslim edin.", sentAt: moment(2026, 12, 31, 23, 30))?.moment == DueMoment(year: 2027, month: 1, day: 1))
    }
}
