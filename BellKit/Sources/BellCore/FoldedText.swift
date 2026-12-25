import Foundation

public struct FoldedText: Sendable {
    public let characters: [Character]
    public let folded: String

    public init(_ text: String) {
        characters = Array(text.precomposedStringWithCanonicalMapping)
        folded = String(characters.map(Self.fold))
    }

    public func original(_ range: NSRange) -> String {
        guard range.location >= 0, range.location + range.length <= characters.count else { return "" }
        return String(characters[range.location..<(range.location + range.length)])
    }

    public static func fold(_ text: String) -> String {
        FoldedText(text).folded
    }

    private static let placeholder: Character = "\u{FFFD}"

    private static func fold(_ character: Character) -> Character {
        switch character {
        case "\r\n", "\r", "\u{2028}", "\u{2029}": return "\n"
        case "İ", "I", "ı": return "i"
        case "’", "‘", "ʼ", "`", "´": return "'"
        case "“", "”", "„", "«", "»": return "\""
        case "\u{2013}", "\u{2014}", "\u{2011}": return "-"
        case "\u{00A0}", "\u{202F}", "\u{2009}", "\t": return " "
        default: break
        }
        if character.isASCII { return Character(character.lowercased()) }
        let plain = String(character).folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        guard plain.utf16.count == 1, let result = plain.first else { return placeholder }
        return result
    }
}

public struct TextPattern: Sendable {
    private let expression: NSRegularExpression

    public init(_ pattern: String) throws {
        expression = try NSRegularExpression(pattern: pattern)
    }

    public init(literal pattern: StaticString) {
        do {
            expression = try NSRegularExpression(pattern: "\(pattern)")
        } catch {
            preconditionFailure("Invalid pattern \(pattern)")
        }
    }

    public func matches(in folded: String) -> [NSTextCheckingResult] {
        expression.matches(in: folded, range: NSRange(location: 0, length: folded.utf16.count))
    }

    public func isFound(in folded: String) -> Bool {
        expression.firstMatch(in: folded, range: NSRange(location: 0, length: folded.utf16.count)) != nil
    }

    public func replacing(in text: String, with replacement: String) -> String {
        expression.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: replacement)
    }
}
