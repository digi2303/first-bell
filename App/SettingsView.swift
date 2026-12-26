import BellCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
            MailSettings()
                .tabItem { Label("Mail", systemImage: "envelope") }
            ImportanceSettings()
                .tabItem { Label("Important mail", systemImage: "star") }
            BriefSettings()
                .tabItem { Label("Briefs", systemImage: "bell") }
            PrivacySettings()
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
            AboutSettings()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 700, height: 480)
    }
}

private struct BriefToggle: View {
    let title: LocalizedStringResource
    let preference: WritableKeyPath<BriefPreferences, Bool> & Sendable
    @Environment(BellModel.self) private var model

    var body: some View {
        Toggle(isOn: Binding(
            get: { model.briefPreferences[keyPath: preference] },
            set: { isOn in model.changeBriefPreferences { [preference] in $0[keyPath: preference] = isOn } }
        )) { Text(title) }
    }
}

private struct GeneralSettings: View {
    @Environment(BellModel.self) private var model

    private var loginItem: LoginItem { model.loginItem }

    var body: some View {
        Form {
            Section {
                RolePicker()
                RoleSuggestion()
            } footer: {
                Text("Teacher Mode leaves out the options for marking your teachers. If you switch back, the teachers you marked are still there.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section { LanguagePicker() } footer: { Text("Changing the language restarts First Bell.") }
            Section {
                Toggle("Open First Bell when you log in", isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
                    .disabled(model.isDemo)
                if loginItem.needsApproval {
                    HStack {
                        Text("Allow First Bell in System Settings, under Login Items.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open System Settings") { loginItem.openSettings() }
                    }
                }
                if loginItem.hasFailed {
                    Text("That didn\u{2019}t work. Try again.")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("First Bell can only prepare your briefs while it\u{2019}s open.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("Show completed for", selection: Binding(
                    get: { model.briefPreferences.doneDays },
                    set: { days in model.changeBriefPreferences { $0.doneDays = days } }
                )) {
                    ForEach([3, 7, 14, 30], id: \.self) { Text("\($0) days").tag($0) }
                }
            } footer: {
                Text("After that, mails and deadlines you marked as done disappear from First Bell\u{2019}s lists. Nothing changes in Mail.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                BriefToggle(title: "Mark as done", preference: \.offersDone)
                BriefToggle(title: "Add to Reminders", preference: \.offersReminders)
                BriefToggle(title: "Add to Calendar", preference: \.offersCalendar)
            } header: {
                Text("Buttons on deadlines")
            } footer: {
                Text("Nothing is added unless you click. Your Mac asks for permission the first time.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { loginItem.check() }
    }
}

struct BriefSettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                ForEach(BriefKind.daily, id: \.self) { BriefTimeRow(kind: $0, title: $0.title) }
                BriefTimeRow(kind: .weeklyRecap, title: "Weekly recap on Sunday")
            } header: {
                Text("Briefs")
            } footer: {
                Text("If your Mac was asleep, you just get the latest brief when it wakes up.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                NotificationState()
                BriefToggle(title: "When something is due within 24 hours", preference: \.deadlineAlerts)
                BriefToggle(title: "Show what the mail says", preference: \.showsContentInNotifications)
            } header: {
                Text("Notifications")
            } footer: {
                Text("If there\u{2019}s nothing new, you won\u{2019}t get a notification. The weekly recap is always silent.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                BriefToggle(title: "Show mail subjects", preference: \.showsContentInWidget)
            } header: {
                Text("Widget")
            } footer: {
                Text("If this is off, the widget only shows dates and the number of important mails.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await model.checkNotifications() }
    }
}

private struct BriefTimeRow: View {
    let kind: BriefKind
    let title: LocalizedStringResource
    @Environment(BellModel.self) private var model

    private var time: BriefTime { model.briefPreferences[kind] }

    private var date: Date {
        Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: .now) ?? .now
    }

    var body: some View {
        HStack {
            Toggle(isOn: Binding(get: { time.isOn }, set: { isOn in model.changeBriefPreferences { [kind] in $0[kind].isOn = isOn } })) {
                Text(title)
            }
            DatePicker(selection: Binding(get: { date }, set: { change($0) }), displayedComponents: .hourAndMinute) {
                Text("Time of \(String(localized: title))")
            }
            .labelsHidden()
            .disabled(!time.isOn)
        }
    }

    private func change(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        guard let hour = parts.hour, let minute = parts.minute else { return }
        model.changeBriefPreferences { [kind] in
            $0[kind].hour = hour
            $0[kind].minute = minute
        }
    }
}

private struct NotificationState: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        switch model.notificationPermission {
        case .unknown: EmptyView()
        case .allowed: LabeledContent("Notifications") { Text("Allowed") }
        case .notAsked:
            LabeledContent("Notifications") { Button("Turn on") { model.askForNotifications() } }
        case .denied:
            LabeledContent("Notifications are off for First Bell") { Button("Open System Settings") { model.openNotificationSettings() } }
        }
    }
}

private struct PreferenceToggle: View {
    let title: LocalizedStringResource
    let preference: WritableKeyPath<MailPreferences, Bool> & Sendable
    @Environment(BellModel.self) private var model

    var body: some View {
        Toggle(isOn: Binding(
            get: { model.preferences[keyPath: preference] },
            set: { isOn in model.changePreferences { [preference] in $0[keyPath: preference] = isOn } }
        )) { Text(title) }
    }
}

struct MailSettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                if model.accounts.isEmpty {
                    Text("Your accounts show up here once First Bell has read your mail.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.accounts) { AccountToggle(account: $0) }
                PreferenceToggle(title: "Open Mail in the background when a brief is due", preference: \.opensMailInBackground)
            } header: {
                Text("Accounts")
            }
            SchoolDomainSection()
            SummarySections()
        }
        .formStyle(.grouped)
    }
}

private struct AccountToggle: View {
    let account: MailAccount
    @Environment(BellModel.self) private var model

    var body: some View {
        Toggle(isOn: Binding(get: { account.isIncluded }, set: { model.setAccount(account, included: $0) })) {
            Text(account.name)
            if let address = account.addresses.first { Text(address) }
        }
    }
}

private struct SchoolDomainSection: View {
    @Environment(BellModel.self) private var model
    @State private var newDomain = ""

    private var cleaned: String {
        MailAddress.domain(of: newDomain.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var canAdd: Bool {
        cleaned.contains(".") && !cleaned.contains(" ") && !cleaned.hasPrefix(".") && !cleaned.hasSuffix(".") && !model.preferences.schoolDomains.contains(cleaned)
    }

    var body: some View {
        Section {
            ForEach(model.preferences.schoolDomains, id: \.self) { domain in
                SchoolDomainLine(domain: domain)
            }
            ForEach(model.suggestedSchoolDomains, id: \.self) { domain in
                DomainSuggestion(domain: domain)
            }
            HStack {
                TextField("Add a domain", text: $newDomain, prompt: Text(verbatim: "school.example"))
                    .onSubmit(add)
                Button("Add", action: add)
                    .disabled(!canAdd)
            }
        } header: {
            Text("Your school\u{2019}s domains")
        } footer: {
            Text("The domain is the part after the @ in a school address. Mail from people there counts as important. If teachers and students have different ones, choose who uses which.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard canAdd else { return }
        let domain = cleaned
        model.changePreferences { $0.schoolDomains.append(domain) }
        newDomain = ""
    }
}

struct DomainSuggestion: View {
    let domain: String
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack {
            Text("Is \(domain) your school?")
            Spacer()
            Button("Yes, add it") { model.changePreferences { $0.schoolDomains.append(domain) } }
            Button("No") { model.changePreferences { $0.dismissedDomainSuggestions.append(domain) } }
        }
    }
}

private struct RemovableLine: View {
    let text: String
    let remove: () -> Void

    var body: some View {
        HStack {
            Text(text)
            Spacer()
            RemoveButton(text: text, remove: remove)
        }
    }
}

struct ImportanceSettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                PreferenceToggle(title: "New assignments", preference: \.newAssignmentAlerts)
                PreferenceToggle(title: "Work that\u{2019}s due soon or missing", preference: \.dueSoonAlerts)
                PreferenceToggle(title: "Returned work and grades", preference: \.workReturnedAlerts)
                PreferenceToggle(title: "Comments and announcements", preference: \.teacherCommentAlerts)
            } header: {
                Text("Class mail")
            } footer: {
                Text("Mail that only confirms you turned something in is always skipped. You can still find it under Skipped.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                if model.rules.isEmpty {
                    Text("No rules yet. To make one, choose \u{201C}Not important\u{201D} from the menu next to a mail.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.rules) { rule in
                    RemovableLine(text: String(localized: rule.explanation)) { model.deleteRule(rule) }
                }
            } header: {
                Text("Your rules")
            }
            if model.preferences.role == .student {
                Section {
                    if model.preferences.teacherAddresses.isEmpty {
                        Text("To add a teacher, choose \u{201C}This is a teacher\u{201D} from the menu next to one of their mails.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.preferences.teacherAddresses, id: \.self) { address in
                        RemovableLine(text: address) { model.setTeacher(false, address: address) }
                    }
                } header: {
                    Text("Teachers")
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct SummarySections: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Section {
            LabeledContent("How they\u{2019}re written") { Text(model.summaryMode.title) }
            Text(model.summaryMode.explanation)
                .foregroundStyle(.secondary)
            PreferenceToggle(title: "Use Apple Intelligence when available", preference: \.usesModel)
            Picker("Summary language", selection: Binding(
                get: { model.preferences.summaryLanguage },
                set: { language in model.changePreferences { $0.summaryLanguage = language } }
            )) {
                Text("Same as my Mac").tag(String?.none)
                Text(verbatim: "English").tag(String?.some("en"))
                Text(verbatim: "T\u{00FC}rk\u{00E7}e").tag(String?.some("tr"))
            }
        } header: {
            Text("Summaries")
        } footer: {
            Text("This applies to new mail. Without Apple Intelligence, you see a sentence from the mail in its own language.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
