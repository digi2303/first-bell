import BellCore
import SwiftUI

struct MailRow: View {
    let mail: MailWithDeadline
    @State private var isChoosingRule = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(mail.item.displaySender)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(mail.item.receivedAt, format: receivedFormat)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                MailActions(mail: mail, isChoosingRule: $isChoosingRule)
            }
            if showsSubject {
                Text(mail.item.subject)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
            }
            Text(mail.item.sentence ?? mail.item.subject)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .help(showsSubject ? "" : mail.item.subject)
            if let deadline = mail.deadline { DeadlineLine(deadline: deadline) }
            if let event = DueText.event(mail.item) { EventLine(text: event) }
            if isChoosingRule { RulePicker(item: mail.item, isShown: $isChoosingRule) }
        }
        .accessibilityElement(children: .contain)
    }

    private var showsSubject: Bool {
        mail.item.sentenceSource == .plain && mail.item.sentence != mail.item.subject && !mail.item.subject.isEmpty
    }

    private var receivedFormat: Date.FormatStyle {
        Calendar.current.isDateInToday(mail.item.receivedAt) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
    }
}

private struct MailActions: View {
    let mail: MailWithDeadline
    @Binding var isChoosingRule: Bool
    @Environment(BellModel.self) private var model

    private var item: MailItem { mail.item }

    var body: some View {
        Menu("Actions", systemImage: "ellipsis") {
            if model.canOpen(item.messageID) {
                Button("Open in Mail") { model.open(item.messageID) }
            }
            if let deadline = mail.deadline, deadline.doneAt == nil, deadline.moment != nil {
                KeeperButtons(mail: mail, deadline: deadline)
            }
            if item.verdict == .maybe {
                Button("This is important") { model.choose(.important, for: item) }
            }
            TeacherButton(address: item.senderAddress)
            Divider()
            Button("Not important\u{2026}") { isChoosingRule = true }
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text("Actions for mail from \(item.displaySender)"))
    }
}

struct KeeperButtons: View {
    let mail: MailWithDeadline
    let deadline: Deadline
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.briefPreferences.offersReminders {
            Button(reminderTitle, systemImage: deadline.reminderAddedAt == nil ? "checklist" : "checkmark") { model.addToReminders(mail) }
                .disabled(deadline.reminderAddedAt != nil)
        }
        if model.briefPreferences.offersCalendar {
            Button(deadline.calendarAddedAt == nil ? LocalizedStringResource("Add to Calendar") : LocalizedStringResource("Added to Calendar"), systemImage: deadline.calendarAddedAt == nil ? "calendar.badge.plus" : "checkmark") { model.addToCalendar(mail) }
                .disabled(deadline.calendarAddedAt != nil)
        }
    }

    private var reminderTitle: LocalizedStringResource {
        if deadline.reminderAddedAt != nil { return "Added to Reminders" }
        return deadline.reminderID == nil ? "Add to Reminders" : "Update the date in Reminders"
    }
}

struct TeacherButton: View {
    let address: String
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.preferences.role == .student {
            if model.isTeacher(address) {
                Button("Not a teacher") { model.setTeacher(false, address: address) }
            } else {
                Button("This is a teacher") { model.setTeacher(true, address: address) }
            }
        }
    }
}

struct DeadlineLine: View {
    let deadline: Deadline
    @Environment(BellModel.self) private var model

    private var isDone: Bool { deadline.doneAt != nil }

    private var isOverdue: Bool {
        guard !isDone, let moment = deadline.moment else { return false }
        return moment.latest(in: .autoupdatingCurrent) < model.now
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Label {
                    Text(DueText.text(for: deadline))
                        .accessibilityLabel(Text("Date: \(DueText.text(for: deadline))"))
                        .strikethrough(isDone)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "calendar")
                        .foregroundStyle(isDone ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(isDone ? .secondary : .primary)
                if isOverdue {
                    Text("Overdue")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.red)
                }
                if let previous = deadline.previousText {
                    Text("Changed. Before: \u{201C}\(previous)\u{201D}")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if model.briefPreferences.offersDone || isDone {
                Button(isDone ? LocalizedStringResource("Not done") : LocalizedStringResource("Mark as done")) {
                    model.setDone(!isDone, deadline: deadline)
                }
                .buttonStyle(.link)
                .font(.callout)
            }
        }
    }
}

private struct EventLine: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text("Date: \(text)"))
        } icon: {
            Image(systemName: "clock")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

struct RulePicker: View {
    enum Choice: Hashable {
        case onlyThis
        case rule(MailRule.Scope)
    }

    let item: MailItem
    @Binding var isShown: Bool
    @State private var choice: Choice
    @Environment(BellModel.self) private var model

    init(item: MailItem, isShown: Binding<Bool>, choice: Choice = .onlyThis) {
        self.item = item
        _isShown = isShown
        _choice = State(initialValue: choice)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Not important", selection: $choice) {
                Text("Only this mail").tag(Choice.onlyThis)
                Text("This sender").tag(Choice.rule(.sender))
                if item.kind != .unclear { Text("This kind of mail").tag(Choice.rule(.kind)) }
                Text("This domain").tag(Choice.rule(.domain))
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel") { isShown = false }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(.top, 4)
    }

    private var explanation: LocalizedStringResource {
        switch choice {
        case .onlyThis: "Moves this mail to the Skipped list. No rule is saved."
        case .rule(let scope): model.makeRule(scope, for: item).explanation
        }
    }

    private func save() {
        switch choice {
        case .onlyThis: model.choose(.skipped, for: item)
        case .rule(let scope): model.addRule(model.makeRule(scope, for: item))
        }
        isShown = false
    }
}
