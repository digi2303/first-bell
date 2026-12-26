import BellCore
import SwiftUI

struct HelpTopic: Identifiable {
    let id: String
    let title: LocalizedStringResource
    let paragraphs: [LocalizedStringResource]

    static func all(for role: SchoolRole) -> [HelpTopic] { [
        HelpTopic(id: "start", title: "The basics", paragraphs: [
            "First Bell looks through the recent mail in Apple Mail and shows you the important ones: one sentence each, plus the deadline if there is one.",
            "Click the bell in the menu bar for a quick look. Click a mail to open it in Mail. For all your deadlines, past briefs and skipped mail, click \u{201C}Open First Bell\u{201D}.",
            "Seen it? Click the circle and the mail leaves the list. It stays in Mail as it is, and you can bring it back under Completed. It disappears from there after a week, or whenever you choose in Settings > General."
        ]),
        HelpTopic(id: "mail", title: "Connecting your mail", paragraphs: [
            "Your account needs to be in the Mail app on this Mac. In Mail, choose Mail > Add Account and sign in there. First Bell never asks for your password.",
            "The first time, your Mac asks if First Bell may control Mail. If you said no, open System Settings > Privacy & Security > Automation and turn on Mail under First Bell.",
            "Some schools don\u{2019}t allow their accounts in Mail. Only your school\u{2019}s IT team can change that."
        ]),
        HelpTopic(id: "important", title: "What counts as important?", paragraphs: [
            "Mail from teachers, homework, exams and mail written directly to you. Newsletters, ads and mail that only confirms you turned something in are skipped.",
            role.correctionHelp,
            "You can switch between Student and Teacher Mode in Settings > General. If teachers and students at your school have different address endings, set that in Settings > Mail.",
            "Nothing gets lost. Every skipped mail is under Skipped, along with the reason."
        ]),
        HelpTopic(id: "deadlines", title: "Deadlines", paragraphs: [
            "First Bell only shows a date if there\u{2019}s one in the mail. If it can\u{2019}t tell which day is meant, it shows the original words. For important dates, check the mail itself.",
            role.ownDeadlineHelp,
            "Use the menu next to a deadline to add it to Reminders or Calendar. If the date changes later, First Bell can update the reminder, but not the calendar entry."
        ]),
        HelpTopic(id: "briefs", title: "Briefs and notifications", paragraphs: [
            "You get a brief in the morning, one after school and one in the evening. On Sunday evening, a recap of the week waits in History. You can change the times in Settings > Briefs.",
            "First Bell has to be open to prepare a brief. If your Mac was asleep, you just get the latest one. If Mail is closed when a brief is due, First Bell opens it in the background. You can turn this off in Settings > Mail.",
            "If there\u{2019}s nothing new, you won\u{2019}t get a notification.",
            "Looking for something older? Open History and search for a name or a word. First Bell searches senders, subjects and summaries, not the full mails."
        ]),
        HelpTopic(id: "widget", title: "Widget", paragraphs: [
            "Right-click your desktop, choose Edit Widgets and search for First Bell. The widget shows your next deadline and how many important mails came today.",
            "It doesn\u{2019}t show mail subjects unless you turn that on in Settings > Briefs. It updates while First Bell is open."
        ]),
        HelpTopic(id: "summaries", title: "Summaries", paragraphs: [
            "If your Mac has Apple Intelligence, it writes the summaries right on your Mac. If not, First Bell shows a sentence from the mail itself.",
            "Summaries can be wrong. If something is important, open the mail itself."
        ]),
        HelpTopic(id: "updates", title: "Updates", paragraphs: [
            "First Bell looks for a new version once a day and always asks before installing it. You can turn this off in Settings > About.",
            "Updates keep all your settings, rules and briefs."
        ]),
        HelpTopic(id: "privacy", title: "Privacy", paragraphs: [
            "Your mail stays on your Mac. First Bell saves short summaries, senders, subjects and dates, but not the full text.",
            "In Settings > Privacy you can see where everything is saved, and delete it all."
        ])
    ] }
}

private extension SchoolRole {
    var correctionHelp: LocalizedStringResource {
        switch self {
        case .student: "If First Bell gets one wrong, open the menu next to the mail. You can tell it that the mail isn\u{2019}t important or that the sender is a teacher. It will remember."
        case .teacher: "If First Bell gets one wrong, open the menu next to the mail and choose \u{201C}Not important\u{201D}. It will remember."
        }
    }

    var ownDeadlineHelp: LocalizedStringResource {
        switch self {
        case .student: "If a teacher only mentions homework in class, you can add it yourself: click the plus button in First Bell. It shows up in your briefs and in the widget like any other deadline."
        case .teacher: "You can add your own deadlines, for grading for example: click the plus button in First Bell. They show up in your briefs and in the widget like any other deadline."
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
                    Text("How things work")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ForEach(HelpTopic.all(for: model.preferences.role)) { TopicView(topic: $0) }
                }
                Divider()
                Button("Go through setup again") { model.restartSetup() }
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
            Text("Is everything working?")
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text("First Bell can check itself and show you how to fix what isn\u{2019}t working.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(model.checkup.isEmpty ? LocalizedStringResource("Check now") : LocalizedStringResource("Check again")) { Task { await model.checkEverything() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isCheckingSetup)
                    .accessibilityIdentifier("check-now")
                Button("Copy report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.diagnostics(), forType: .string)
                    hasCopied = true
                }
                if model.isCheckingSetup { ProgressView().controlSize(.small) }
            }
            if hasCopied {
                Text("Copied. It only contains counts and settings, nothing from your mail.")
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
