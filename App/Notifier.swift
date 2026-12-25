import BellCore
import UserNotifications

@MainActor
final class Notifier: NSObject {
    enum Permission {
        case unknown
        case notAsked
        case allowed
        case denied
    }

    enum Target: Equatable, Sendable {
        case brief(Int64)
        case deadlines
    }

    var onOpen: ((Target) -> Void)? {
        didSet {
            guard let onOpen, let waiting else { return }
            self.waiting = nil
            onOpen(waiting)
        }
    }

    private var waiting: Target?
    private let center = UNUserNotificationCenter.current()
    nonisolated private static let briefPrefix = "brief-"

    override init() {
        super.init()
        center.delegate = self
    }

    func permission() async -> Permission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func ask() async -> Permission {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await permission()
    }

    func post(_ notice: BriefNotice, showsContent: Bool) async -> Bool {
        var counts: [String] = []
        if notice.newMailCount > 0 { counts.append(String(localized: "Important new mail: \(notice.newMailCount)")) }
        if notice.dueCount > 0 {
            counts.append(notice.kind == .evening ? String(localized: "Due tomorrow: \(notice.dueCount)") : String(localized: "Due today: \(notice.dueCount)"))
        }
        return await post(identifier: Self.briefPrefix + String(notice.briefID), title: String(localized: notice.kind.title), body: showsContent ? shortened(notice.lines) : counts.joined(separator: "\n"))
    }

    func post(_ notice: DeadlineNotice, showsContent: Bool) async -> Bool {
        let hidden = String(localized: "Open First Bell to see your deadlines: \(notice.deadlineIDs.count)")
        return await post(identifier: "deadlines", title: String(localized: "Due within 24 hours"), body: showsContent ? shortened(notice.lines) : hidden)
    }

    func removeAll() {
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }

    private func shortened(_ lines: [String]) -> String {
        lines.prefix(3).joined(separator: "\n") + (lines.count > 3 ? "\n\u{2026}" : "")
    }

    private func post(identifier: String, title: String, body: String) async -> Bool {
        guard await permission() == .allowed else { return false }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
            return true
        } catch {
            return false
        }
    }

    private func open(_ target: Target) {
        guard let onOpen else {
            waiting = target
            return
        }
        onOpen(target)
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping @Sendable () -> Void) {
        let identifier = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let brief = identifier.hasPrefix(Self.briefPrefix) ? Int64(identifier.dropFirst(Self.briefPrefix.count)) : nil
            Task { @MainActor in open(brief.map(Target.brief) ?? .deadlines) }
        }
        completionHandler()
    }
}
