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
        var shownName = name
        let cut = name.range(of: marker)
        if let cut {
            let person = name[..<cut.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if !person.isEmpty { shownName = person }
        }
        let unresolved = ResolvedSender(name: shownName, address: address, groupAddress: nil)
        guard let headers else { return unresolved }
        let candidates = [headers["x-original-sender"], headers["x-original-from"], headers["reply-to"]]
            .compactMap { $0 }
            .map { MailAddress.parse($0).address }
        let group = listAddress(headers)
        if let group, address != group, candidates.contains(address), belongsTogether(address, group) {
            return ResolvedSender(name: shownName, address: address, groupAddress: group)
        }
        guard address == group || cut != nil && headers["list-id"] != nil,
              let original = candidates.first(where: { $0 != address && belongsTogether($0, address) }) else { return unresolved }
        return ResolvedSender(name: shownName, address: original, groupAddress: address)
    }

    private static func listAddress(_ headers: MailHeaders) -> String? {
        guard let field = headers["mailing-list"]?.lowercased(), field.hasPrefix("list ") else { return nil }
        let address = field.dropFirst(5).prefix { $0 != ";" && $0 != " " }
        return address.contains("@") ? String(address) : nil
    }

    private static func belongsTogether(_ first: String, _ second: String) -> Bool {
        guard first.filter({ $0 == "@" }).count == 1, !first.contains(" "), !first.contains(",") else { return false }
        return MailAddress.domain(of: first, isWithin: MailAddress.domain(of: second)) || MailAddress.domain(of: second, isWithin: MailAddress.domain(of: first))
    }
}
