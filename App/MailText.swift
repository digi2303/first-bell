import BellCore
import BellSummary
import Foundation

extension MailItem {
    var displaySender: String { senderName.isEmpty ? senderAddress : senderName }
}

extension MailKind {
    var title: LocalizedStringResource {
        switch self {
        case .submissionReceipt: "Submission receipts"
        case .newAssignment: "New assignments"
        case .dueSoon: "Due soon or missing work"
        case .workReturned: "Returned work and grades"
        case .teacherComment: "Comments and announcements"
        case .coursework: "Homework and exams"
        case .person: "Mail from people"
        case .security: "Security notices"
        case .newsletter: "Newsletters and promotions"
        case .unclear: "Other mail"
        case .ownDeadline: "Added by you"
        }
    }
}

extension VerdictReason {
    var explanation: LocalizedStringResource {
        switch self {
        case .ownRuleAlways, .ownRuleNever: "One of your rules"
        case .ownChoice: "You decided this"
        case .receipt: "Automatic receipt for submitted work"
        case .schoolAlert: "School alert"
        case .alertSwitchedOff: "This school alert is switched off"
        case .coursework: "About homework, an exam or a deadline"
        case .markedTeacher: "You marked this sender as a teacher"
        case .schoolStaff: "Looks like school staff"
        case .schoolPerson: "Written by someone at your school"
        case .directPerson: "Written directly to you"
        case .securityNotice: "Security notice"
        case .bulk: "Newsletter or promotion"
        case .modelSaysImportant: "Apple Intelligence found it important"
        case .modelSaysUnimportant: "Apple Intelligence found it unimportant"
        case .unclear: "No clear reason to show it"
        }
    }
}

extension BriefKind {
    var title: LocalizedStringResource {
        switch self {
        case .morning: "Morning brief"
        case .afterSchool: "After school brief"
        case .evening: "Evening brief"
        case .weeklyRecap: "Weekly recap"
        }
    }
}

extension BriefSection.Topic {
    var title: LocalizedStringResource {
        switch self {
        case .dueToday: "Due today"
        case .dueTomorrow: "Due tomorrow"
        case .newAssignments: "New assignments"
        case .newMail: "New mail"
        case .openItems: "Still open"
        case .security: "Security notices"
        case .finished: "Finished"
        case .weekMail: "Mail that mattered"
        }
    }
}

extension MailRule {
    var explanation: LocalizedStringResource {
        switch (action, scope) {
        case (.never, .sender): "Always skip mail from \(value)"
        case (.never, .domain): "Always skip mail from everyone at \(value)"
        case (.never, .kind): "Always skip this kind: \(kindTitle)"
        case (.always, .sender): "Always show mail from \(value)"
        case (.always, .domain): "Always show mail from everyone at \(value)"
        case (.always, .kind): "Always show this kind: \(kindTitle)"
        }
    }

    private var kindTitle: String {
        String(localized: (MailKind(rawValue: value) ?? .unclear).title)
    }
}

extension SummaryMode {
    var title: LocalizedStringResource {
        self == .model ? "Written by Apple Intelligence on this Mac" : "First useful sentence of each mail"
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .model: "Summaries are made on this Mac. Your mail is not sent anywhere."
        case .systemTooOld: "Written summaries need macOS 26 and a Mac that supports Apple Intelligence."
        case .macNotSupported: "This Mac does not support Apple Intelligence."
        case .turnedOff: "This Mac supports Apple Intelligence, but it is switched off. You can turn it on in System Settings under Apple Intelligence & Siri."
        case .downloading: "Apple Intelligence is still downloading. Written summaries start by themselves when it is ready."
        case .languageMissing: "Apple Intelligence does not support this language yet. You can choose another one below."
        case .disabledByUser: "Written summaries are switched off."
        }
    }
}

enum DueText {
    static func event(_ item: MailItem, calendar: Calendar = .autoupdatingCurrent) -> String? {
        guard let text = item.eventText else { return nil }
        let quoted = "\u{201C}\(text)\u{201D}"
        guard let day = item.eventDate?.startOfDay(in: calendar) else { return quoted }
        return "\(quoted) (\(day.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.wide))))"
    }

    static func text(for deadline: Deadline) -> String {
        text(deadline.moment, original: deadline.originalText)
    }

    static func text(_ moment: DueMoment?, original: String, isRelative: Bool = true, calendar: Calendar = .autoupdatingCurrent) -> String {
        guard let moment else { return "\u{201C}\(original)\u{201D}" }
        let date = moment.hasTime ? moment.latest(in: calendar) : moment.startOfDay(in: calendar)
        guard isRelative, calendar.isDateInToday(date) || calendar.isDateInTomorrow(date) else {
            var style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
            if !calendar.isDate(date, equalTo: .now, toGranularity: .year) { style = style.year() }
            if moment.hasTime { style = style.hour().minute() }
            return date.formatted(style)
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .medium
        formatter.timeStyle = moment.hasTime ? .short : .none
        formatter.doesRelativeDateFormatting = true
        return formatter.string(from: date)
    }
}
