import BellCore
import BellSummary
import Foundation

public struct ClassifierInput: Sendable {
    public var senderName: String
    public var senderAddress: String
    public var subject: String
    public var headers: MailHeaders?
    public var body: String?
    public var groupAddress: String?

    public init(senderName: String, senderAddress: String, groupAddress: String? = nil, subject: String, headers: MailHeaders?, body: String?) {
        self.senderName = senderName
        self.senderAddress = senderAddress.lowercased()
        self.groupAddress = groupAddress?.lowercased()
        self.subject = subject
        self.headers = headers
        self.body = body
    }
}

public struct Decision: Equatable, Sendable {
    public var kind: MailKind
    public var verdict: Verdict
    public var reason: VerdictReason
    public var needsBody: Bool

    public init(_ kind: MailKind, _ verdict: Verdict, _ reason: VerdictReason, needsBody: Bool = false) {
        self.kind = kind
        self.verdict = verdict
        self.reason = reason
        self.needsBody = needsBody
    }
}

public struct MailClassifier: Sendable {
    private let library: PatternLibrary
    private let preferences: MailPreferences
    private let rules: [MailRule]
    private let ownAddresses: Set<String>

    private static let quoted = TextPattern(literal: "\"[^\"]{1,200}\"|(?<![a-z0-9])'[^'\"]{2,200}'(?![a-z0-9])")

    public init(library: PatternLibrary = .bundled, preferences: MailPreferences, rules: [MailRule], ownAddresses: Set<String>) {
        self.library = library
        self.preferences = preferences
        self.rules = rules
        self.ownAddresses = Set(ownAddresses.map { $0.lowercased() })
    }

    public func classify(_ mail: ClassifierInput) -> Decision {
        let decision = decideByContent(mail)
        guard let rule = ownRule(for: mail, kind: decision.kind) else { return decision }
        return rule.action == .always
            ? Decision(decision.kind, .important, .ownRuleAlways)
            : Decision(decision.kind, .skipped, .ownRuleNever)
    }

    private func ownRule(for mail: ClassifierInput, kind: MailKind) -> MailRule? {
        let matching = rules.filter { rule in
            rule.matches(address: mail.senderAddress, kind: kind) || mail.groupAddress.map { rule.matches(address: $0, kind: kind) } == true
        }
        return matching.first { $0.scope == .sender } ?? matching.first { $0.scope == .kind } ?? matching.first
    }

    private func decideByContent(_ mail: ClassifierInput) -> Decision {
        let sender = Sender(mail, library: library, preferences: preferences)
        let subject = FoldedText.fold(mail.subject)
        let bareSubject = Self.quoted.replacing(in: subject, with: " ")
        let opening = FoldedText.fold(String((mail.body ?? "").prefix(1500)))
        let bareOpening = Self.quoted.replacing(in: opening, with: " ")

        if let notice = schoolNotice(sender, subject: bareSubject, opening: bareOpening, hasBody: mail.body != nil) { return notice }

        let isPromotion = library.promotion.isFound(in: subject) && !sender.isSchool
        if !sender.isPerson, library.security.isFound(in: subject) || SecretRedactor.containsCode(mail.subject + "\n" + (mail.body ?? "").prefix(600)) {
            return Decision(.security, .security, .securityNotice)
        }
        if !isPromotion {
            if library.coursework.isFound(in: subject) { return Decision(.coursework, .important, .coursework) }
            if sender.isPerson || sender.isSchool, !sender.isBulk, library.coursework.isFound(in: opening) {
                return Decision(.coursework, .important, .coursework)
            }
        }
        if preferences.isMarkedTeacher(mail.senderAddress) { return Decision(.person, .important, .markedTeacher) }
        if sender.isPerson {
            if sender.isSchool {
                return Decision(.person, .important, looksLikeStaff(mail) ? .schoolStaff : .schoolPerson)
            }
            guard let headers = mail.headers else { return Decision(.unclear, .maybe, .unclear, needsBody: true) }
            if !headers.isDiscussionList, headers.recipients.contains(where: ownAddresses.contains) {
                return Decision(.person, .important, .directPerson)
            }
        }
        if sender.isBulk || isPromotion { return Decision(.newsletter, .skipped, .bulk) }
        return Decision(.unclear, .maybe, .unclear, needsBody: mail.body == nil)
    }

    private func looksLikeStaff(_ mail: ClassifierInput) -> Bool {
        switch preferences.audience(of: MailAddress.domain(of: mail.senderAddress)) {
        case .teachers: return true
        case .students: return false
        case .everyone:
            let signature = FoldedText.fold(String((mail.body ?? "").suffix(300)))
            return library.staffHints.isFound(in: FoldedText.fold(mail.senderName)) || library.staffHints.isFound(in: signature)
        }
    }

    private func schoolNotice(_ sender: Sender, subject: String, opening: String, hasBody: Bool) -> Decision? {
        guard sender.isAutomatic || sender.isSchoolService else { return nil }
        let isSchoolRelated = sender.isSchoolService || sender.isSchool || library.schoolWords.isFound(in: subject)
        guard isSchoolRelated else { return nil }

        if library.comment.isFound(in: subject) { return alert(.teacherComment) }
        if library.missing.isFound(in: subject) { return alert(.dueSoon) }
        if library.receipt.isFound(in: subject) {
            if library.comment.isFound(in: opening) { return alert(.teacherComment) }
            return Decision(.submissionReceipt, .skipped, .receipt, needsBody: !hasBody)
        }
        if library.returned.isFound(in: subject) { return alert(.workReturned) }
        if library.assignment.isFound(in: subject) { return alert(.newAssignment) }
        if library.dueSoon.isFound(in: subject) { return alert(.dueSoon) }

        guard sender.isSchoolService else { return nil }
        guard hasBody else { return Decision(.unclear, .maybe, .unclear, needsBody: true) }
        if library.comment.isFound(in: opening) { return alert(.teacherComment) }
        if library.missing.isFound(in: opening) { return alert(.dueSoon) }
        if library.receipt.isFound(in: opening) { return Decision(.submissionReceipt, .skipped, .receipt) }
        if library.returned.isFound(in: opening) { return alert(.workReturned) }
        if library.assignment.isFound(in: opening) { return alert(.newAssignment) }
        if library.dueSoon.isFound(in: opening) { return alert(.dueSoon) }
        return Decision(.unclear, .maybe, .unclear)
    }

    private func alert(_ kind: MailKind) -> Decision {
        preferences.allows(kind) ? Decision(kind, .important, .schoolAlert) : Decision(kind, .skipped, .alertSwitchedOff)
    }

    private struct Sender {
        let isAutomatic: Bool
        let isBulk: Bool
        let isSchool: Bool
        let isSchoolService: Bool
        let isPerson: Bool

        init(_ mail: ClassifierInput, library: PatternLibrary, preferences: MailPreferences) {
            let local = FoldedText.fold(mail.senderAddress.split(separator: "@").first.map(String.init) ?? "")
            isSchoolService = library.schoolServices.contains { MailAddress.domain(of: mail.senderAddress, isWithin: $0) }
            isSchool = [mail.senderAddress, mail.groupAddress].compactMap { $0 }.contains(where: preferences.isSchool)
            let looksAutomatic = library.automaticSenders.isFound(in: local) || local.contains("noreply") || local.contains("no-reply")
            isAutomatic = looksAutomatic || mail.headers?.isAutomatic == true
            let looksBulk = library.bulkSenders.isFound(in: local) || mail.headers?.isBulk == true
            isBulk = looksBulk && !(mail.headers?.isDiscussionList == true && isSchool)
            isPerson = !isAutomatic && !isBulk && !isSchoolService && (isSchool || !library.sharedSenders.isFound(in: local))
        }
    }
}
