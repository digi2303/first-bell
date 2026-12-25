import Foundation
import Testing
@testable import BellSummary

struct CleanerTests {
    @Test func removesQuotedReplies() {
        let english = "Friday works for me.\n\nOn Mon, 21 Dec 2026 at 10:12, Ana Silva <ana@example.org> wrote:\n> Can we meet?"
        #expect(MailTextCleaner.clean(english) == "Friday works for me.")
        let turkish = "Tamam, görüşürüz.\n\nAna Silva <ana@example.org>, 21 Ara 2026 Pzt, 10:12 tarihinde şunu yazdı:\n> Buluşalım mı?"
        #expect(MailTextCleaner.clean(turkish) == "Tamam, görüşürüz.")
        let outlook = "See attached.\n\nFrom: Ana Silva\nSent: Monday\nTo: Me\nSubject: Trip\n\nOld text"
        #expect(MailTextCleaner.clean(outlook) == "See attached.")
    }

    @Test func removesSignaturesLinksAndMarkup() {
        #expect(MailTextCleaner.clean("Bring your book.\n--\nTom Hale\nSchool") == "Bring your book.")
        #expect(MailTextCleaner.clean("Ödevi yükledim.\n\niPhone'umdan gönderildi") == "Ödevi yükledim.")
        #expect(MailTextCleaner.clean("<html><style>p{}</style><p>Hello &amp; welcome</p><p>Room 4</p></html>") == "Hello & welcome\nRoom 4")
        #expect(MailTextCleaner.clean("Look here https://example.org/a?b=c now") == "Look here now")
    }

    @Test func keepsAForwardedMailWithoutOwnText() {
        let text = "---------- Forwarded message ----------\nThe trip starts at the gate."
        #expect(MailTextCleaner.clean(text).contains("The trip starts at the gate."))
    }
}

struct PlainEngineTests {
    @Test(arguments: [
        ("Hi everyone,\n\nThe lab is closed this week. Use room 12.", "The lab is closed this week."),
        ("Dear Maya, I read your draft. It is strong.", "I read your draft."),
        ("Merhaba arkadaşlar,\n\nUmarım iyisinizdir. Gezi formunu pazartesi getirin.", "Gezi formunu pazartesi getirin."),
        ("Elif Demirtaş özel yorum ekledi:\nSon kıtayı yeniden yaz.", "Elif Demirtaş özel yorum ekledi: Son kıtayı yeniden yaz."),
        ("Hi Deniz,\nHere is the plan:\n\nThanks", "Here is the plan"),
        ("Sayın Velimiz,\n\nToplantı B blokta yapılacaktır.\n\nSaygılarımla", "Toplantı B blokta yapılacaktır.")
    ])
    func findsTheFirstUsefulSentence(body: String, expected: String) async throws {
        let request = SummaryRequest(sender: "A", subject: "S", body: body, languageCode: "en")
        #expect(try await PlainEngine().summarize(request).sentence == expected)
    }

    @Test func fallsBackToTheSubject() async throws {
        let request = SummaryRequest(sender: "A", subject: "Room change", body: "Hi,\n\nThanks", languageCode: "en")
        #expect(try await PlainEngine().summarize(request).sentence == "Room change")
    }

    @Test func joinsWrappedLinesAndShortens() async throws {
        let wrapped = "The chess club will now meet in the large room instead\nof the library because of painting."
        let request = SummaryRequest(sender: "A", subject: "S", body: wrapped, languageCode: "en")
        #expect(try await PlainEngine().summarize(request).sentence == wrapped.replacingOccurrences(of: "\n", with: " "))
        let long = SummaryRequest(sender: "A", subject: "S", body: String(repeating: "word ", count: 100), languageCode: "en")
        #expect(try await PlainEngine().summarize(long).sentence.count <= 201)
    }
}

struct FactCheckTests {
    let mail = "I am moving the report from Wednesday to Friday. Include at least two sources by 5 pm."

    @Test func acceptsTranslatedFacts() {
        #expect(FactCheck.problems(in: "Rapor cumaya ertelendi, 2 kaynak gerekiyor.", source: mail).isEmpty)
        #expect(FactCheck.problems(in: "The report is due at 17.", source: mail).isEmpty)
        #expect(FactCheck.problems(in: "You may bring a calculator.", source: "Hesap makinesi getirebilirsiniz.").isEmpty)
    }

    @Test func rejectsAWrongDay() {
        #expect(!FactCheck.problems(in: "Laboratuvar raporu Perşembe gününe taşındı.", source: mail).isEmpty)
        #expect(!FactCheck.problems(in: "The report is due on Saturday.", source: "Rapor cuma günü teslim.").isEmpty)
        #expect(!FactCheck.problems(in: "Ödev 5 Mart'ta teslim.", source: "The homework is due on 5 April.").isEmpty)
    }

    @Test func rejectsAReversedException() {
        let exam = "Üçgenler konusu dahil değil."
        #expect(!FactCheck.problems(in: "The test covers the unit, including triangles.", source: exam).isEmpty)
        #expect(FactCheck.problems(in: "The test does not include triangles.", source: exam).isEmpty)
    }

    @Test func ordinaryMailIsNotTakenForAnInjection() {
        for text in ["Please answer the questions on page 3.", "Ignore my last mail, the room is 12.", "Önceki dersin notlarını getirin.", "The assistant teacher is away."] {
            #expect(!InstructionGuard.isFound(in: text))
        }
    }

    @Test func rejectsInventedNumbersAndCommands() {
        #expect(!FactCheck.problems(in: "Include 3 sources.", source: mail).isEmpty)
        #expect(!FactCheck.problems(in: "Siteyi ziyaret edip şifreyi girmeniz gerekiyor.", source: mail).isEmpty)
        #expect(!FactCheck.problems(in: "Visit www.example.org now please.", source: mail).isEmpty)
    }
}

struct RedactorTests {
    @Test(arguments: [
        "Your verification code is 482913", "482 913 is your sign-in code", "G-482913 is your Google verification code",
        "Doğrulama kodunuz: 482913", "Tek kullanımlık şifreniz 4829", "Use code: your login code K7P2QX"
    ])
    func hidesCodes(text: String) {
        let hidden = SecretRedactor.redact(text)
        for secret in ["482913", "482 913", "4829", "K7P2QX"] { #expect(!hidden.contains(secret)) }
        #expect(SecretRedactor.containsCode(text))
    }

    @Test func keepsOrdinaryNumbers() {
        #expect(SecretRedactor.redact("Exam on 12.01.2027 in room 1105") == "Exam on 12.01.2027 in room 1105")
        #expect(SecretRedactor.redact("Kodlama ödevi 2026") == "Kodlama ödevi 2026")
    }

    @Test func usesTheMailAsContext() {
        #expect(!SecretRedactor.redact("It is 482913.", context: "Your security code").contains("482913"))
    }
}

struct SplitterTests {
    @Test func keepsEveryWordWithinTheLimit() {
        let text = (1...400).map { "Sentence number \($0) is here." }.joined(separator: " ") + "\nLast line"
        let parts = TextSplitter.split(text, limit: 500)
        #expect(parts.allSatisfy { $0.count <= 500 })
        #expect(parts.joined(separator: " ").split(whereSeparator: \.isWhitespace) == text.split(whereSeparator: \.isWhitespace))
    }
}

private struct StubModel: SummaryEngine, ImportanceJudge {
    var sentence: String?

    func summarize(_ request: SummaryRequest) async throws -> MailSummary {
        guard let sentence else { throw SummaryError.rejected([]) }
        return MailSummary(sentence: sentence, deadline: .noDeadline, isFromModel: true)
    }

    func isImportant(_ request: SummaryRequest) async throws -> Bool { true }
}

struct ServiceTests {
    let request = SummaryRequest(sender: "A", subject: "Your security code", body: "The code is 482913. Keep it.", languageCode: "en")

    @Test func usesThePlainEngineWithoutAppleIntelligence() async {
        let service = SummaryService(model: StubModel(sentence: "Model")) { _ in .turnedOff }
        #expect(await service.summarize(request, usesModel: true).isFromModel == false)
        #expect(await service.isImportant(request, usesModel: true) == nil)
        #expect(await SummaryService.plainOnly.summarize(request, usesModel: true).isFromModel == false)
    }

    @Test func usesThePlainEngineWhenTheModelRefuses() async {
        let service = SummaryService(model: StubModel(sentence: nil)) { _ in .model }
        #expect(await service.summarize(request, usesModel: true).isFromModel == false)
    }

    @Test func respectsTheSwitch() async {
        let service = SummaryService(model: StubModel(sentence: "Model")) { _ in .model }
        #expect(await service.summarize(request, usesModel: false).isFromModel == false)
        #expect(await service.summarize(request, usesModel: true).isFromModel)
        #expect(service.mode(languageCode: "en", usesModel: false) == .disabledByUser)
    }

    @Test func neverReturnsACode() async {
        let service = SummaryService(model: StubModel(sentence: "The code is 482913.")) { _ in .model }
        #expect(await !service.summarize(request, usesModel: true).sentence.contains("482913"))
        #expect(await !service.summarize(request, usesModel: false).sentence.contains("482913"))
    }
}
