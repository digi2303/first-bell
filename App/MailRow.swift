import BellCore
import SwiftUI

struct MailRow: View {
    let mail: MailWithDeadline
    @State private var isChoosingRule = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            RowMark(mail: mail)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(mail.item.displaySender)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                        .allowsHitTesting(false)
                    Spacer(minLength: 4)
                    Text(mail.item.receivedAt, format: receivedFormat)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                    MailActions(mail: mail, isChoosingRule: $isChoosingRule)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if showsSubject {
                        Text(mail.item.subject)
                            .lineLimit(2)
                    }
                    Text(mail.item.sentence ?? mail.item.subject)
                        .foregroundStyle(showsSubject ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let deadline = mail.deadline { DeadlineLine(deadline: deadline) }
                    if let event = DueText.event(mail.item) { EventLine(text: event) }
                }
                .font(.callout)
                .allowsHitTesting(false)
                if isChoosingRule { RulePicker(item: mail.item, isShown: $isChoosingRule) }
            }
        }
        .background { OpenArea(item: mail.item, tip: showsSubject ? nil : mail.item.subject) }
        .contentShape(.rect)
        .contextMenu { MailMenuItems(mail: mail, isChoosingRule: $isChoosingRule) }
        .accessibilityElement(children: .contain)
    }

    private var showsSubject: Bool {
        mail.item.sentenceSource == .plain && mail.item.sentence != mail.item.subject && !mail.item.subject.isEmpty
    }

    private var receivedFormat: Date.FormatStyle {
        Calendar.current.isDateInToday(mail.item.receivedAt) ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute()
    }
}

private struct OpenArea: View {
    let item: MailItem
    let tip: String?
    @State private var isHovered = false
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.canOpen(item.messageID) {
            Button { model.open(item.messageID) } label: {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary.opacity(isHovered ? 0.6 : 0))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(-7)
            .onHover { isHovered = $0 }
            .help(tip ?? "")
            .accessibilityLabel(Text("Open in Mail"))
        }
    }
}

struct RowMark: View {
    let mail: MailWithDeadline
    @Environment(BellModel.self) private var model

    var body: some View {
        Group {
            if mail.deadline == nil || model.briefPreferences.offersDone || mail.isDone {
                DoneButton(isDone: mail.isDone) { model.setDone(!mail.isDone, for: mail) }
            } else {
                Image(systemName: "calendar")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: 20)
    }
}

struct DoneButton: View {
    let isDone: Bool
    let toggle: () -> Void
    @State private var target: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let pause = Duration.milliseconds(300)

    private var title: LocalizedStringResource { isDone ? "Mark as not done" : "Mark as done" }
    private var looksDone: Bool { target ?? isDone }

    var body: some View {
        Button(action: change) {
            Label { Text(title) } icon: {
                Image(systemName: looksDone ? "checkmark.circle.fill" : "circle")
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(.rect)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.title3)
        .foregroundStyle(looksDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
        .help(Text(title))
        .onChange(of: isDone) { target = nil }
    }

    private func change() {
        guard target == nil else { return }
        guard !reduceMotion else { return toggle() }
        withAnimation(.snappy(duration: 0.2)) { target = !isDone }
        Task {
            try? await Task.sleep(for: Self.pause)
            toggle()
            try? await Task.sleep(for: Self.pause)
            target = nil
        }
    }
}

private struct MailMenuItems: View {
    let mail: MailWithDeadline
    @Binding var isChoosingRule: Bool
    @Environment(BellModel.self) private var model

    private var item: MailItem { mail.item }

    var body: some View {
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
}

private struct MailActions: View {
    let mail: MailWithDeadline
    @Binding var isChoosingRule: Bool

    var body: some View {
        Menu {
            MailMenuItems(mail: mail, isChoosingRule: $isChoosingRule)
        } label: {
            Label("More actions", systemImage: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(QuietIconStyle(size: 22))
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text("Actions for mail from \(mail.item.displaySender)"))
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
                Button("This isn\u{2019}t a teacher") { model.setTeacher(false, address: address) }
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
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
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
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.red)
                }
            }
            if let previous = deadline.previousText {
                Text("Date changed. It was \u{201C}\(previous)\u{201D}")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                Text("Everything from this sender").tag(Choice.rule(.sender))
                if item.kind != .unclear { Text("All mail of this kind").tag(Choice.rule(.kind)) }
                Text("Everyone at this domain").tag(Choice.rule(.domain))
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Text(explanation)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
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
        case .onlyThis: "Only this mail moves to Skipped."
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
