import BellCore
import Foundation

public struct PatternLibrary: Sendable {
    struct Group: Sendable {
        let patterns: [TextPattern]

        init(_ sources: [String], whole: Bool = false) throws {
            patterns = try sources.map { try TextPattern(whole ? "^(\($0))$" : $0) }
        }

        func isFound(in folded: String) -> Bool {
            patterns.contains { $0.isFound(in: folded) }
        }
    }

    private struct File: Decodable {
        let schoolServices, automaticSenders, bulkSenders, sharedSenders, personalDomains, schoolDomains: [String]
        let comment, missing, receipt, returned, dueSoon, assignment: [String]
        let schoolWords, coursework, exam, security, promotion, staffHints: [String]
    }

    let schoolServices: [String]
    let personalDomains: Set<String>
    let automaticSenders, bulkSenders, sharedSenders, schoolDomains: Group
    let comment, missing, receipt, returned, dueSoon, assignment: Group
    let schoolWords, coursework, exam, security, promotion, staffHints: Group

    public init(data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        schoolServices = file.schoolServices
        personalDomains = Set(file.personalDomains)
        automaticSenders = try Group(file.automaticSenders, whole: true)
        bulkSenders = try Group(file.bulkSenders, whole: true)
        sharedSenders = try Group(file.sharedSenders, whole: true)
        schoolDomains = try Group(file.schoolDomains)
        comment = try Group(file.comment)
        missing = try Group(file.missing)
        receipt = try Group(file.receipt)
        returned = try Group(file.returned)
        dueSoon = try Group(file.dueSoon)
        assignment = try Group(file.assignment)
        schoolWords = try Group(file.schoolWords)
        coursework = try Group(file.coursework)
        exam = try Group(file.exam)
        security = try Group(file.security)
        promotion = try Group(file.promotion)
        staffHints = try Group(file.staffHints)
    }

    public static let bundled: PatternLibrary = {
        guard let url = Bundle.module.url(forResource: "patterns", withExtension: "json"),
              let data = try? Data(contentsOf: url), let library = try? PatternLibrary(data: data) else {
            preconditionFailure("The mail patterns are missing or invalid")
        }
        return library
    }()

    public func suggestedSchoolDomains(for accounts: [MailAccount]) -> [String] {
        let domains = accounts.flatMap(\.addresses).map(MailAddress.domain(of:))
        return Array(Set(domains.filter { !$0.isEmpty && !personalDomains.contains($0) && schoolDomains.isFound(in: $0) })).sorted()
    }

    public func mentionsExam(_ text: String) -> Bool {
        exam.isFound(in: FoldedText.fold(text))
    }
}
