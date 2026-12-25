import BellCore
import Foundation
import NaturalLanguage

public struct PlainEngine: SummaryEngine {
    private static let greetingLine = TextPattern(literal: "^(hi|hello|dear|hey|greetings|good (morning|afternoon|evening|day)|merhaba|merhabalar|selam|sevgili|sayin|degerli|iyi (gunler|aksamlar|sabahlar)|gunaydin)\\b[^.!?,]{0,60}[,!.:]?$")
    private static let inlineGreeting = TextPattern(literal: "^(hi|hello|dear|hey|good (morning|afternoon|evening|day)|merhaba|merhabalar|selam|sevgili|sayin|degerli|iyi (gunler|aksamlar|sabahlar)|gunaydin)\\b[^.!?,\\n]{0,40}[,!.]\\s+")
    private static let pleasantry = TextPattern(literal: "^(i hope (you|this|everyone|all)\\b|hope (you|this)\\b|how are you|trust you are|umarim\\b.{0,40}(iyi|guzel)|nasilsin|iyi misin)")
    private static let closing = TextPattern(literal: "^((best|kind|warm) (regards|wishes)|best|regards|thanks|thank you|many thanks|sincerely|cheers|yours|iyi (calismalar|gunler|dersler|aksamlar)|saygilar|saygilarimla|tesekkurler|tesekkur ederim|sevgiler|basarilar)\\b.{0,30}$")
    private static let letters = TextPattern(literal: "[a-z].*[a-z].*[a-z]")
    private static let maximumLength = 200

    public init() {}

    public func summarize(_ request: SummaryRequest) async throws -> MailSummary {
        let sentence = Self.firstUsefulSentence(in: request.body) ?? request.subject
        return MailSummary(sentence: Self.shorten(sentence), deadline: .notAsked, isFromModel: false)
    }

    static func firstUsefulSentence(in body: String) -> String? {
        var introduction = ""
        for block in blocks(of: body) {
            var block = block
            if greetingLine.isFound(in: FoldedText.fold(block)) { continue }
            if let greeting = inlineGreeting.matches(in: FoldedText.fold(block)).first {
                block = String(Array(block.precomposedStringWithCanonicalMapping).dropFirst(greeting.range.length))
            }
            for sentence in sentences(of: block) {
                let folded = FoldedText.fold(sentence)
                if greetingLine.isFound(in: folded) || pleasantry.isFound(in: folded) || closing.isFound(in: folded) { continue }
                guard sentence.count >= 8, letters.isFound(in: folded) else { continue }
                let useful = introduction + (introduction.isEmpty ? sentence.prefix(1).localizedUppercase + sentence.dropFirst() : sentence)
                if introduction.isEmpty, useful.hasSuffix(":") {
                    introduction = useful + " "
                    continue
                }
                return useful
            }
        }
        return introduction.isEmpty ? nil : introduction.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
    }

    private static func blocks(of body: String) -> [String] {
        var blocks: [String] = []
        var current = ""
        for line in body.components(separatedBy: "\n") {
            if line.isEmpty {
                if !current.isEmpty { blocks.append(current) }
                current = ""
                continue
            }
            let wasWrapped = blocks.last != nil || !current.isEmpty
            if current.isEmpty {
                current = line
            } else if wasWrapped, (current.components(separatedBy: "\n").last ?? "").count > 50 {
                current += " " + line
            } else {
                blocks.append(current)
                current = line
            }
        }
        if !current.isEmpty { blocks.append(current) }
        return blocks
    }

    private static func sentences(of text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map {
            text[$0].trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func shorten(_ sentence: String) -> String {
        guard sentence.count > maximumLength else { return sentence }
        let cut = sentence.prefix(maximumLength)
        let end = cut.lastIndex(of: " ") ?? cut.endIndex
        return cut[..<end].trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")) + "\u{2026}"
    }
}
