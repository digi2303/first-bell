import Foundation

public enum TextSplitter {
    public static func split(_ text: String, limit: Int) -> [String] {
        precondition(limit > 0)
        guard text.count > limit else { return [text] }
        var parts: [String] = []
        var current = ""
        for paragraph in text.components(separatedBy: "\n") {
            for piece in pieces(of: paragraph, limit: limit) {
                if !current.isEmpty && current.count + piece.count + 1 > limit {
                    parts.append(current)
                    current = ""
                }
                current += current.isEmpty ? piece : "\n" + piece
            }
        }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    private static func pieces(of paragraph: String, limit: Int) -> [String] {
        var pieces: [String] = []
        var rest = Substring(paragraph)
        while rest.count > limit {
            let window = rest.prefix(limit)
            let end = window.lastIndex(of: ".").map(window.index(after:)) ?? window.lastIndex(of: " ") ?? window.endIndex
            let cut = end > rest.startIndex ? end : window.endIndex
            pieces.append(rest[..<cut].trimmingCharacters(in: .whitespaces))
            rest = rest[cut...].drop { $0 == " " }
        }
        pieces.append(String(rest))
        return pieces
    }
}
