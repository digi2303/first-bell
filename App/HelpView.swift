import BellCore
import SwiftUI

struct HelpTopic: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let paragraphs: [LocalizedStringResource]

    static func all(for role: SchoolRole) -> [HelpTopic] { [
        HelpTopic(id: "start", title: "How First Bell works", paragraphs: [
            "First Bell reads the recent mail in the inboxes of Apple Mail. It shows what is important, with one sentence and the deadline.",
            "Click the bell in the menu bar for a quick look. Choose Open First Bell in its menu for all deadlines, earlier briefs and skipped mail."
        ]),
        HelpTopic(id: "mail", title: "Connecting Mail", paragraphs: [
            "Your account has to be in the Mail app on this Mac. In Mail, choose Mail, then Add Account, and sign in there. First Bell never asks for your password.",
            "The first time, your Mac asks whether First Bell may control Mail. If you said no, open System Settings, Privacy & Security, Automation, and switch on Mail under First Bell.",
            "Some schools block Mail for their accounts. Only the IT staff of your school can change that."
        ]),
        HelpTopic(id: "important", title: "What counts as important", paragraphs: [
            "Mail from teachers, homework, exams and mail written directly to you counts as important. Receipts for submitted work, newsletters and promotions are skipped.",
            role.correctionHelp,
            "Choose Student or Teacher Mode in Settings, General. In Settings, Mail you can say which school domain teachers use and which one students use.",
            "Nothing disappears. You find every skipped mail and the reason under Skipped."
        ]),
        HelpTopic(id: "deadlines", title: "Deadlines", paragraphs: [
            "First Bell shows a date only when it finds one in the mail. If the date is not clear, it shows the original words. Please check important dates in the mail itself.",
            role.ownDeadlineHelp,
            "You can add a deadline to Reminders or Calendar from the menu next to a mail. If the date changes later, First Bell can update the reminder. An entry in Calendar stays as it is."
        ]),
        HelpTopic(id: "briefs", title: "Briefs and notifications", paragraphs: [
            "There is a morning, an after school and an evening brief. On Sunday evening you also get a weekly recap in History. You can change the times in Settings.",
            "First Bell has to be open to prepare a brief. If your Mac was asleep, you get only the latest one.",
            "A brief with nothing new does not send a notification.",
            "To find something again, open History and type a name or a word in the search field. First Bell searches senders, subjects and summaries, not the full mails."
        ]),
        HelpTopic(id: "widget", title: "Widget", paragraphs: [
            "Right-click your desktop, choose Edit Widgets and search for First Bell. The widget shows your next deadline and the number of important mails today.",
            "It shows no mail text unless you allow subjects in Settings under Briefs. It is updated while First Bell is open."
        ]),
        HelpTopic(id: "summaries", title: "Summaries", paragraphs: [
            "If your Mac supports Apple Intelligence, it writes the sentences on this Mac. Otherwise First Bell shows the first useful sentence of the mail.",
            "A written summary can be wrong. Open the mail when it matters."
        ]),
        HelpTopic(id: "updates", title: "Updates", paragraphs: [
            "First Bell looks for a new version once a day and asks before it installs anything. You can turn this off in Settings, General.",
            "Your settings, mail rules and briefs stay when you update."
        ]),
        HelpTopic(id: "privacy", title: "Privacy", paragraphs: [
            "Your mail stays on this Mac. First Bell saves short summaries, senders, subjects and dates, but not the full text of your mail.",
            "Settings, Privacy shows where the data is. You can delete everything there."
        ])
    ] }
}

private extension SchoolRole {
    var correctionHelp: LocalizedStringResource {
        switch self {
        case .student: "If something is wrong, open the menu next to a mail. You can say that it is not important, or that the sender is a teacher. First Bell remembers it."
        case .teacher: "If something is wrong, open the menu next to a mail and say that it is not important. First Bell remembers it."
        }
    }

    var ownDeadlineHelp: LocalizedStringResource {
        switch self {
        case .student: "If a teacher mentions homework only in class, add it yourself. In the First Bell window, open Deadlines and click the plus button. It appears in your briefs and in the widget like the others."
        case .teacher: "You can add your own deadlines, for example for grades. In the First Bell window, open Deadlines and click the plus button. They appear in your briefs and in the widget like the others."
        }
    }
}

struct HelpView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                CheckupSection()
                Divider()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Guide")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(HelpTopic.all(for: model.preferences.role)) { TopicView(topic: $0) }
                }
                Divider()
                Button("Open setup again") { model.restartSetup() }
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(minWidth: 480, minHeight: 400)
    }
}

private struct CheckupSection: View {
    @Environment(BellModel.self) private var model
    @State private var hasCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Check my setup")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Tests each part of First Bell and shows how to fix what does not work.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(model.checkup.isEmpty ? LocalizedStringResource("Check now") : LocalizedStringResource("Check again")) { Task { await model.checkEverything() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isCheckingSetup)
                    .accessibilityIdentifier("check-now")
                Button("Copy diagnostics") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.diagnostics(), forType: .string)
                    hasCopied = true
                }
                if model.isCheckingSetup { ProgressView().controlSize(.small) }
            }
            if hasCopied {
                Text("Copied. The text contains only counts and settings, no mail content.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.checkup.isEmpty { CheckupList() }
        }
    }
}

private struct TopicView: View {
    let topic: HelpTopic
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(topic.paragraphs.indices, id: \.self) { index in
                    Text(topic.paragraphs[index])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .textSelection(.enabled)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(topic.title).font(.headline).togglesOnClick($isOpen)
        }
    }
}
