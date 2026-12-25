import BellCore
import Testing
@testable import BellMail

struct SenderTests {
    private let group = "all@lakeside.example"

    private func resolve(_ name: String, _ headers: String) -> ResolvedSender {
        SenderResolver.resolve(name: name, address: group, headers: MailHeaders(headers))
    }

    @Test func findsThePersonBehindAGroup() {
        let sender = resolve("Elif Demir' via Lakeside All", "List-ID: <all.lakeside.example>\nX-Original-Sender: elif@lakeside.example")
        #expect(sender == ResolvedSender(name: "Elif Demir", address: "elif@lakeside.example", groupAddress: group))
    }

    @Test func doesNotBelieveAForeignAddress() {
        let sender = resolve("Elif Demir' via Lakeside All", "List-ID: <all.lakeside.example>\nX-Original-Sender: someone@else.example")
        #expect(sender == ResolvedSender(name: "Elif Demir", address: group, groupAddress: nil))
    }

    @Test func leavesOtherSendersAlone() {
        #expect(resolve("Train via Ankara", "").name == "Train via Ankara")
        #expect(resolve("Elif' via All", "X-Original-Sender: elif@lakeside.example").address == group)
    }

    @Test func aRuleForTheGroupStillWorks() {
        let rule = MailRule(action: .never, scope: .sender, value: group, createdAt: .now)
        let classifier = MailClassifier(library: .bundled, preferences: MailPreferences(), rules: [rule], ownAddresses: [])
        let decision = classifier.classify(ClassifierInput(senderName: "Elif", senderAddress: "elif@lakeside.example", groupAddress: group, subject: "Hi", headers: nil, body: nil))
        #expect(decision.verdict == .skipped)
    }
}
