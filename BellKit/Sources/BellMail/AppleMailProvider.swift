import AppKit
import BellCore
import os

public final class AppleMailProvider: MailProvider {
    private enum Place: Sendable {
        case unifiedChild(Int)
        case named(account: Int, mailbox: String)

        var object: MailObject {
            switch self {
            case .unifiedChild(let index): MailObject.root.property("inmb").element("mbxp", index: index)
            case .named(let account, let mailbox): MailObject.root.element("mact", index: account).element("mbxp", name: mailbox)
            }
        }
    }

    private struct Visit {
        let mail: NSRunningApplication
        let observer: any NSObjectProtocol
        var wasUsed = false
    }

    private let visit = OSAllocatedUnfairLock<Visit?>(uncheckedState: nil)
    private let places = OSAllocatedUnfairLock<[String: Place]>(initialState: [:])
    private let queue = DispatchQueue(label: "com.digi.firstbell.mail", qos: .utility, attributes: .concurrent)

    public init() {}

    public func openMail() async -> Bool {
        if MailEvents.isMailRunning { return true }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MailEvents.mailIdentifier) else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        guard let mail = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration) else { return false }
        let observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { [visit] notification in
            let active = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard active?.bundleIdentifier == MailEvents.mailIdentifier else { return }
            visit.withLock { $0?.wasUsed = true }
        }
        visit.withLockUnchecked { $0 = Visit(mail: mail, observer: observer) }
        return true
    }

    public func closeMailIfUntouched() async {
        guard let current = visit.withLockUnchecked({ $0 }) else { return }
        defer {
            NSWorkspace.shared.notificationCenter.removeObserver(current.observer)
            visit.withLockUnchecked { $0 = nil }
        }
        for _ in 0..<3 {
            guard isUntouched(current.mail) else { return }
            current.mail.terminate()
            for _ in 0..<40 {
                if current.mail.isTerminated { return }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func isUntouched(_ mail: NSRunningApplication) -> Bool {
        let wasUsed = visit.withLockUnchecked { $0?.wasUsed ?? true }
        return !wasUsed && !mail.isTerminated && mail.isHidden && !mail.isActive
    }

    public func access(asking: Bool) async -> MailAccess {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: MailEvents.mailIdentifier) != nil else { return .mailMissing }
        guard MailEvents.isMailRunning else { return .mailClosed }
        let status = await onQueue { () -> OSStatus in
            let target = NSAppleEventDescriptor(bundleIdentifier: MailEvents.mailIdentifier)
            guard let address = target.aeDesc else { return OSStatus(procNotFound) }
            return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking)
        }
        switch Int(status) {
        case Int(noErr): return .allowed
        case -1744: return .notAsked
        case Int(procNotFound): return .mailClosed
        default: return .denied
        }
    }

    public func inboxes() async throws -> [MailInbox] {
        let found = try await throwingOnQueue { () -> [(MailInbox, Place)] in
            let root = MailObject.root
            let children = (try? MailEvents.count("mbxp", of: root.property("inmb"))) ?? 0
            if children > 0 {
                return try (1...children).map { index in
                    let place = Place.unifiedChild(index)
                    return (try Self.inbox(at: place, account: place.object.property("mact")), place)
                }
            }
            let accounts = try MailEvents.count("mact", of: root)
            guard accounts > 0 else { return [] }
            return try (1...accounts).compactMap { index in
                let account = root.element("mact", index: index)
                let names = try MailEvents.list(account.all("mbxp").property("pnam")).compactMap(\.stringValue)
                guard let name = names.first(where: { ["inbox", "gelen kutusu"].contains(FoldedText.fold($0)) }) else { return nil }
                let place = Place.named(account: index, mailbox: name)
                return (try Self.inbox(at: place, account: account), place)
            }
        }
        places.withLock { $0 = Dictionary(found.map { ($0.0.account.id, $0.1) }, uniquingKeysWith: { first, _ in first }) }
        return found.map(\.0)
    }

    private static func inbox(at place: Place, account: MailObject) throws -> MailInbox {
        let identifier = try MailEvents.get(account.property("ID  ")).stringValue ?? ""
        guard !identifier.isEmpty else { throw MailProviderError.notFound }
        let name = try MailEvents.get(account.property("pnam")).stringValue ?? ""
        let addresses = (try? MailEvents.list(account.property("emad")).compactMap(\.stringValue)) ?? []
        return MailInbox(
            account: MailAccount(id: identifier, name: name, addresses: addresses.filter { $0.contains("@") }),
            messageCount: try MailEvents.count("mssg", of: place.object)
        )
    }

    public func envelopes(account: String, positions: ClosedRange<Int>) async throws -> [MailEnvelope] {
        let place = try place(of: account)
        return try await throwingOnQueue {
            let messages = place.object.elements("mssg", positions)
            for _ in 0..<3 {
                let identifiers = try MailEvents.list(messages.property("ID  ")).map { Int($0.int32Value) }
                let messageIDs = try MailEvents.list(messages.property("meid")).map { $0.stringValue ?? "" }
                let senders = try MailEvents.list(messages.property("sndr")).map { $0.stringValue ?? "" }
                let subjects = try MailEvents.list(messages.property("subj")).map { $0.stringValue ?? "" }
                let dates = try MailEvents.list(messages.property("rdrc")).map { $0.dateValue ?? .distantPast }
                let after = try MailEvents.list(messages.property("ID  ")).map { Int($0.int32Value) }
                guard identifiers == after, [messageIDs.count, senders.count, subjects.count, dates.count].allSatisfy({ $0 == identifiers.count }) else { continue }
                return identifiers.indices.map { index in
                    MailEnvelope(
                        libraryID: identifiers[index],
                        messageID: messageIDs[index].isEmpty ? "\(account):\(identifiers[index])" : messageIDs[index],
                        sender: senders[index], subject: subjects[index], receivedAt: dates[index]
                    )
                }
            }
            throw MailProviderError.notFound
        }
    }

    public func headers(account: String, libraryID: Int) async throws -> String {
        let place = try place(of: account)
        return try await throwingOnQueue {
            try MailEvents.get(place.object.element("mssg", identifier: libraryID).property("alhe"), timeout: 5).stringValue ?? ""
        }
    }

    public func body(account: String, libraryID: Int) async throws -> String {
        let place = try place(of: account)
        return try await throwingOnQueue {
            try MailEvents.get(place.object.element("mssg", identifier: libraryID).property("ctnt"), asText: true, timeout: 10).stringValue ?? ""
        }
    }

    private func place(of account: String) throws -> Place {
        guard let place = places.withLock({ $0[account] }) else { throw MailProviderError.notFound }
        return place
    }

    private func onQueue<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in queue.async { continuation.resume(returning: work()) } }
    }

    private func throwingOnQueue<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result(catching: work)) }
        }
    }
}
