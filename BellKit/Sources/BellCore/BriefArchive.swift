import Foundation

public struct BriefMatch: Identifiable, Equatable, Sendable {
    public var entry: BriefEntry
    public var kind: BriefKind
    public var date: Date

    public var id: Int64 { entry.id }
}

public struct BriefArchive: Sendable {
    private let lines: [(match: BriefMatch, text: String)]

    public init(_ briefs: [Brief], subjects: [String: String] = [:]) {
        var seen = Set<Int64>()
        lines = briefs.sorted { $0.scheduledAt > $1.scheduledAt }.flatMap { brief in
            brief.content.sections.flatMap(\.entries).filter { seen.insert($0.id).inserted }.map { entry in
                var entry = entry
                if entry.subject == nil, let subject = subjects[entry.messageID], subject != entry.text { entry.subject = subject }
                let text = [entry.sender, entry.text, entry.subject, entry.dueText].compactMap { $0 }.joined(separator: "\n")
                return (BriefMatch(entry: entry, kind: brief.kind, date: brief.scheduledAt), FoldedText.fold(text))
            }
        }
    }

    public func matches(for query: String) -> [BriefMatch] {
        let words = FoldedText.fold(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return lines.filter { line in words.allSatisfy { line.text.contains($0) } }.map(\.match)
    }
}
