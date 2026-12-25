import BellCore
import Foundation

public struct ResolvedSender: Equatable, Sendable {
    public var name: String
    public var address: String
    public var groupAddress: String?
}

public enum SenderResolver {
    private static let marker = "' via "

    public static func resolve(name: String, address: String, headers: MailHeaders?) -> ResolvedSender {
        guard let cut = name.range(of: marker) else { return ResolvedSender(name: name, address: address, groupAddress: nil) }
        let person = name[..<cut.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        let cleaned = ResolvedSender(name: person.isEmpty ? name : person, address: address, groupAddress: nil)
        guard let headers, headers["list-id"] != nil || headers["mailing-list"] != nil else { return cleaned }
        let candidates = [headers["x-original-sender"], headers["x-original-from"], headers["reply-to"]]
            .compactMap { $0 }
            .map { MailAddress.parse($0).address }
        guard let original = candidates.first(where: { $0 != address && belongsTogether($0, address) }) else { return cleaned }
        return ResolvedSender(name: cleaned.name, address: original, groupAddress: address)
    }

    private static func belongsTogether(_ first: String, _ second: String) -> Bool {
        guard first.filter({ $0 == "@" }).count == 1, !first.contains(" "), !first.contains(",") else { return false }
        return MailAddress.domain(of: first, isWithin: MailAddress.domain(of: second)) || MailAddress.domain(of: second, isWithin: MailAddress.domain(of: first))
    }
}
