import BellCore
import SwiftUI

struct DeadlineDraft: Identifiable, Equatable {
    static let longestTitle = 200

    let id = UUID()
    var itemID: Int64?
    var title = ""
    var date: Date
    var hasTime = false

    var trimmedTitle: String {
        String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestTitle))
    }

    func moment(in calendar: Calendar) -> DueMoment {
        let day = DueMoment(day: date, calendar: calendar)
        guard hasTime else { return day }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return day.at(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }
}

struct DeadlineForm: View {
    @State private var draft: DeadlineDraft
    @FocusState private var isTitleFocused: Bool
    @Environment(BellModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let earliest: Date

    init(draft: DeadlineDraft, today: Date) {
        _draft = State(initialValue: draft)
        earliest = min(draft.date, today)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(draft.itemID == nil ? LocalizedStringResource("New deadline") : LocalizedStringResource("Edit deadline"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding([.horizontal, .top], 20)
            Form {
                TextField("What\u{2019}s due?", text: $draft.title, prompt: Text("Math worksheet"))
                    .focused($isTitleFocused)
                    .accessibilityIdentifier("deadline-title")
                DatePicker("Day", selection: $draft.date, in: earliest..., displayedComponents: .date)
                Toggle("Set a time", isOn: $draft.hasTime)
                    .accessibilityIdentifier("deadline-has-time")
                if draft.hasTime {
                    DatePicker("Time", selection: $draft.date, displayedComponents: .hourAndMinute)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(draft.itemID == nil ? LocalizedStringResource("Add") : LocalizedStringResource("Save")) {
                    model.save(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.trimmedTitle.isEmpty)
                .accessibilityIdentifier("deadline-save")
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 420)
        .onAppear { isTitleFocused = true }
    }
}

struct OwnDeadlineRow: View {
    let mail: MailWithDeadline
    @State private var isAskingToDelete = false
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            RowMark(mail: mail)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(mail.item.subject)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("Added by you")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Menu {
                        menuItems
                    } label: {
                        Label("More actions", systemImage: "ellipsis")
                    }
                    .menuStyle(.button)
                    .buttonStyle(QuietIconStyle(size: 22))
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel(Text("Actions for \(mail.item.subject)"))
                }
                if let deadline = mail.deadline { DeadlineLine(deadline: deadline) }
                if isAskingToDelete { question }
            }
        }
        .contentShape(.rect)
        .contextMenu { menuItems }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var menuItems: some View {
        Button("Edit\u{2026}") { model.editDeadline(mail) }
        if let deadline = mail.deadline, deadline.doneAt == nil { KeeperButtons(mail: mail, deadline: deadline) }
        Divider()
        Button("Delete\u{2026}") { isAskingToDelete = true }
    }

    private var isKeptElsewhere: Bool {
        mail.deadline?.reminderID != nil || mail.deadline?.calendarAddedAt != nil
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Delete this deadline?")
            if isKeptElsewhere {
                Text("Anything you added to Reminders or Calendar stays there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { isAskingToDelete = false }
                    .keyboardShortcut(.cancelAction)
                Button("Delete", role: .destructive) { model.deleteDeadline(mail) }
                    .accessibilityIdentifier("deadline-delete")
            }
            .controlSize(.small)
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .padding(.top, 4)
    }
}
