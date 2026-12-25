import BellCore
import EventKit

enum KeeperResult {
    case added(identifier: String)
    case denied
    case failed
}

enum KeeperAccess {
    case notAsked
    case allowed
    case denied
}

struct KeeperEntry {
    var title: String
    var notes: String
    var moment: DueMoment
}

@MainActor
protocol TaskKeeper {
    var reminderAccess: KeeperAccess { get }
    var calendarAccess: KeeperAccess { get }
    func addReminder(_ entry: KeeperEntry, replacing identifier: String?) async -> KeeperResult
    func addEvent(_ entry: KeeperEntry) async -> KeeperResult
}

@MainActor
final class DemoTaskKeeper: TaskKeeper {
    let reminderAccess = KeeperAccess.notAsked
    let calendarAccess = KeeperAccess.notAsked

    func addReminder(_ entry: KeeperEntry, replacing identifier: String?) async -> KeeperResult { .added(identifier: "demo") }
    func addEvent(_ entry: KeeperEntry) async -> KeeperResult { .added(identifier: "demo") }
}

@MainActor
final class AppleTaskKeeper: TaskKeeper {
    private lazy var events = EKEventStore()

    var reminderAccess: KeeperAccess { access(to: .reminder) }
    var calendarAccess: KeeperAccess { access(to: .event) }

    private func access(to type: EKEntityType) -> KeeperAccess {
        switch EKEventStore.authorizationStatus(for: type) {
        case .notDetermined: .notAsked
        case .fullAccess: .allowed
        case .writeOnly: type == .event ? .allowed : .denied
        default: .denied
        }
    }

    func addReminder(_ entry: KeeperEntry, replacing identifier: String?) async -> KeeperResult {
        if EKEventStore.authorizationStatus(for: .reminder) != .fullAccess {
            guard (try? await requestReminders()) == true else { return .denied }
        }
        let earlier = identifier.flatMap { events.calendarItem(withIdentifier: $0) as? EKReminder }
        let reminder = earlier ?? EKReminder(eventStore: events)
        if earlier == nil {
            guard let list = events.defaultCalendarForNewReminders() else { return .failed }
            reminder.calendar = list
            reminder.title = entry.title
            reminder.notes = entry.notes
        }
        let moment = entry.moment
        reminder.dueDateComponents = DateComponents(year: moment.year, month: moment.month, day: moment.day, hour: moment.hour, minute: moment.minute)
        do {
            try events.save(reminder, commit: true)
            return .added(identifier: reminder.calendarItemIdentifier)
        } catch {
            return .failed
        }
    }

    func addEvent(_ entry: KeeperEntry) async -> KeeperResult {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status != .writeOnly, status != .fullAccess {
            guard (try? await requestEvents()) == true else { return .denied }
        }
        guard let calendar = events.defaultCalendarForNewEvents else { return .failed }
        let event = EKEvent(eventStore: events)
        event.calendar = calendar
        event.title = entry.title
        event.notes = entry.notes
        event.isAllDay = !entry.moment.hasTime
        let date = entry.moment.hasTime ? entry.moment.latest(in: .current) : entry.moment.startOfDay(in: .current)
        event.startDate = date
        event.endDate = date
        do {
            try events.save(event, span: .thisEvent, commit: true)
            return .added(identifier: event.calendarItemIdentifier)
        } catch {
            return .failed
        }
    }

    private func requestReminders() async throws -> Bool {
        let isAllowed: Bool = try await withCheckedThrowingContinuation { continuation in
            events.requestFullAccessToReminders { @Sendable granted, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: granted) }
            }
        }
        events.reset()
        return isAllowed
    }

    private func requestEvents() async throws -> Bool {
        let isAllowed: Bool = try await withCheckedThrowingContinuation { continuation in
            events.requestWriteOnlyAccessToEvents { @Sendable granted, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: granted) }
            }
        }
        events.reset()
        return isAllowed
    }
}
