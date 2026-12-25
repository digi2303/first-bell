import BellCore
import BellSummary
import Foundation

extension MailItem {
    var displaySender: String { senderName.isEmpty ? senderAddress : senderName }
}

extension MailKind {
    var title: LocalizedStringResource {
        switch self {
        case .submissionReceipt: "\u{201C}Turned in\u{201D} mail"
        case .newAssignment: "New assignments"
        case .dueSoon: "Work that\u{2019}s due soon or missing"
        case .workReturned: "Returned work and grades"
        case .teacherComment: "Comments and announcements"
        case .coursework: "Homework and exams"
        case .person: "Personal mail"
        case .security: "Security notices"
        case .newsletter: "Newsletters and ads"
        case .unclear: "Other mail"
        case .ownDeadline: "Added by you"
        }
    }
}

extension VerdictReason {
    var explanation: LocalizedStringResource {
        switch self {
        case .ownRuleAlways, .ownRuleNever: "Because of one of your rules"
        case .ownChoice: "Your choice"
        case .receipt: "Just confirms that you turned something in"
        case .schoolAlert: "About one of your classes"
        case .alertSwitchedOff: "You turned off this kind of class mail"
        case .coursework: "About homework, an exam or a deadline"
        case .markedTeacher: "You marked this sender as a teacher"
        case .schoolStaff: "Seems to be from school staff"
        case .schoolPerson: "Written by someone at your school"
        case .directPerson: "Written directly to you"
        case .securityNotice: "Security notice"
        case .bulk: "Newsletter or ad"
        case .modelSaysImportant: "Apple Intelligence thinks it\u{2019}s important"
        case .modelSaysUnimportant: "Apple Intelligence thinks it\u{2019}s not important"
        case .unclear: "Doesn\u{2019}t seem important"
        }
    }
}

extension BriefKind {
    var title: LocalizedStringResource {
        switch self {
        case .morning: "Morning brief"
        case .afterSchool: "After-school brief"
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
        case .openItems: "Still to do"
        case .security: "Security notices"
        case .finished: "Completed"
        case .weekMail: "Important mail this week"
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
        self == .model ? "Written by Apple Intelligence on this Mac" : "A sentence from the mail itself"
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .model: "Summaries are written on your Mac. Your mail isn\u{2019}t sent anywhere."
        case .systemTooOld: "Summaries need macOS 26 and a Mac that supports Apple Intelligence."
        case .macNotSupported: "This Mac doesn\u{2019}t support Apple Intelligence."
        case .turnedOff: "Apple Intelligence is turned off on this Mac. You can turn it on in System Settings > Apple Intelligence & Siri."
        case .downloading: "Apple Intelligence is still downloading. Summaries will start on their own once it\u{2019}s ready."
        case .languageMissing: "Apple Intelligence doesn\u{2019}t support this language yet. You can pick another one below."
        case .disabledByUser: "Apple Intelligence summaries are turned off."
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
