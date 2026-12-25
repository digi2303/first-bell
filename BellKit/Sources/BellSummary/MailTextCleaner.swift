import BellCore
import Foundation

public enum MailTextCleaner {
    private static let markup = TextPattern(literal: "(?i)<(html|body|div|p|br|table|span|td|a)\\b[^>]*>")
    private static let hiddenBlocks = TextPattern(literal: "(?is)<(style|script|head)\\b.*?</\\1>")
    private static let lineBreaks = TextPattern(literal: "(?i)<br[^>]*>|</(p|div|tr|li|h[1-6])>")
    private static let tags = TextPattern(literal: "<[^<>]{1,2000}>")
    private static let links = TextPattern(literal: "(?i)<?\\b(https?://|www\\.)[^\\s<>]+>?")
    private static let invisible = TextPattern(literal: "[\\u200B-\\u200F\\u2060\\uFEFF\\u00AD\\u034F\\uFFFC]")
    private static let spaces = TextPattern(literal: "[ \\t\\u00A0]{2,}")
    private static let replyHeader = TextPattern(literal: "^(on .{5,160} wrote:|.{5,200}(sunu yazdi|sunlari yazdi|yazdi):)$")
    private static let originalMarker = TextPattern(literal: "^[-_]{2,} ?(original message|orijinal ileti|orijinal mesaj|ozgun ileti|forwarded message|iletilen mesaj|iletilmis ileti)")
    private static let fromLine = TextPattern(literal: "^\\*?(from|kimden|gonderen):\\*? ?.+")
    private static let nextHeaderLine = TextPattern(literal: "^\\*?(sent|date|to|subject|gonderildi|gonderme tarihi|tarih|kime|konu):")
    private static let deviceSignature = TextPattern(literal: "^(sent from my .{2,40}|get outlook for .{2,20}|.{2,30}(imdan|umdan|dan|den) gonderildi\\.?)$")

    public static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if markup.isFound(in: text) {
            text = hiddenBlocks.replacing(in: text, with: "")
            text = lineBreaks.replacing(in: text, with: "\n")
            text = tags.replacing(in: text, with: "")
            text = decodeEntities(text)
        }
        text = invisible.replacing(in: text, with: "")
        text = links.replacing(in: text, with: "")
        let lines = text.components(separatedBy: "\n").map {
            spaces.replacing(in: $0, with: " ").trimmingCharacters(in: .whitespaces)
        }
        let own = tidy(withoutQuotes(lines))
        return own.count >= 3 ? own : tidy(lines)
    }

    private static func withoutQuotes(_ lines: [String]) -> [String] {
        var kept: [String] = []
        for (index, line) in lines.enumerated() {
            let folded = FoldedText.fold(line)
            if line == "--" || deviceSignature.isFound(in: folded) || originalMarker.isFound(in: folded) { break }
            if replyHeader.isFound(in: folded) { break }
            if index + 1 < lines.count, folded.hasPrefix("on "), replyHeader.isFound(in: folded + " " + FoldedText.fold(lines[index + 1])) { break }
            if fromLine.isFound(in: folded), lines[(index + 1)...].prefix(4).contains(where: { nextHeaderLine.isFound(in: FoldedText.fold($0)) }) { break }
            if line.hasPrefix(">") { continue }
            kept.append(line)
        }
        return kept
    }

    private static func tidy(_ lines: [String]) -> String {
        var result: [String] = []
        for line in lines where !(line.isEmpty && (result.last?.isEmpty ?? true)) { result.append(line) }
        return result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntities(_ text: String) -> String {
        let named = ["&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&rsquo;": "'", "&amp;": "&"]
        return named.sorted { $0.key != "&amp;" && $1.key == "&amp;" }.reduce(text) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
    }
}
