import BellCore
import Foundation

public struct MailHeaders: Sendable, Equatable {
    private let fields: [String: [String]]

    public init(_ raw: String) {
        var fields: [String: [String]] = [:]
        var name = ""
        for line in raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n") {
            if let first = line.first, first == " " || first == "\t" {
                guard var values = fields[name], let last = values.popLast() else { continue }
                fields[name] = values + [last + " " + line.trimmingCharacters(in: .whitespaces)]
            } else if let colon = line.firstIndex(of: ":") {
                name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                fields[name, default: []].append(line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
            }
        }
        self.fields = fields
    }

    public subscript(_ name: String) -> String? { fields[name.lowercased()]?.first }

    public var isAutomatic: Bool {
        if let value = self["auto-submitted"]?.lowercased(), !value.hasPrefix("no") { return true }
        return self["x-auto-response-suppress"] != nil && self["list-unsubscribe"] != nil || self["x-autoreply"] != nil
    }

    public var isBulk: Bool {
        let precedence = self["precedence"]?.lowercased() ?? ""
        return self["list-unsubscribe"] != nil || precedence == "bulk" || precedence == "junk" || self["x-campaign-id"] != nil || self["x-mailchimp-id"] != nil
    }

    public var isDiscussionList: Bool {
        self["list-id"] != nil && self["list-post"] != nil || self["precedence"]?.lowercased() == "list"
    }

    public var recipients: [String] {
        Self.addresses(in: ["to", "cc"].compactMap { fields[$0]?.joined(separator: ",") }.joined(separator: ","))
    }

    public var threadRoot: String? {
        let references = Self.identifiers(in: self["references"] ?? "")
        return references.first ?? Self.identifiers(in: self["in-reply-to"] ?? "").first
    }

    private static let addressPattern = TextPattern(literal: "[^\\s<>,;:\"()]+@[^\\s<>,;:\"()]+")
    private static let identifierPattern = TextPattern(literal: "<[^<>\\s]+>")

    private static func addresses(in text: String) -> [String] {
        let source = text as NSString
        return addressPattern.matches(in: text).map { source.substring(with: $0.range).lowercased() }
    }

    private static func identifiers(in text: String) -> [String] {
        let source = text as NSString
        return identifierPattern.matches(in: text).map { source.substring(with: $0.range).trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }
    }
}
