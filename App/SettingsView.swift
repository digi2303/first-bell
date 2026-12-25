import BellCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
            MailSettings()
                .tabItem { Label("Mail", systemImage: "envelope") }
            AlertSettings()
                .tabItem { Label("School alerts", systemImage: "graduationcap") }
            RuleSettings()
                .tabItem { Label("Rules", systemImage: "list.bullet") }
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
                Text("In Teacher Mode you cannot mark people as your teacher. People you marked before come back in Student Mode.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section { LanguagePicker() } footer: { Text("First Bell restarts when you change the language.") }
            Section {
                Toggle("Open First Bell when you log in", isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) }))
                    .disabled(model.isDemo)
                if loginItem.needsApproval {
                    HStack {
                        Text("Please allow First Bell in System Settings under Login Items.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open System Settings") { loginItem.openSettings() }
                    }
                }
                if loginItem.hasFailed {
                    Text("This could not be changed. Please try again.")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Briefs are only prepared while First Bell is open.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Check for updates automatically", isOn: Binding(get: { model.updater.checksAutomatically }, set: { model.updater.setChecksAutomatically($0) }))
                    .disabled(model.isDemo)
                LabeledContent("Version \(model.appVersion)") {
                    Button("Check Now") { model.updater.check() }
                        .disabled(!model.updater.canCheck)
                }
            } header: {
                Text("Updates")
            }
            Section {
                BriefToggle(title: "Mark as done", preference: \.offersDone)
                BriefToggle(title: "Add to Reminders", preference: \.offersReminders)
                BriefToggle(title: "Add to Calendar", preference: \.offersCalendar)
            } header: {
                Text("Actions for deadlines")
            } footer: {
                Text("Nothing is added without a click. Your Mac asks for permission the first time.")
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
                Text("If your Mac was asleep, you get only the latest brief after it wakes up.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                NotificationState()
                BriefToggle(title: "Deadline within 24 hours", preference: \.deadlineAlerts)
                BriefToggle(title: "Show mail content in notifications", preference: \.showsContentInNotifications)
            } header: {
                Text("Notifications")
            } footer: {
                Text("A brief with nothing new does not send a notification. The weekly recap never sends one.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                BriefToggle(title: "Show mail subjects in the widget", preference: \.showsContentInWidget)
            } header: {
                Text("Widget")
            } footer: {
                Text("Without this, the widget shows only dates and the number of important mails.")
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
                    Text("Your accounts appear here after First Bell has read Mail once.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.accounts) { AccountToggle(account: $0) }
            } header: {
                Text("Accounts")
            }
            SchoolDomainSection()
            Section {
                PreferenceToggle(title: "Open Mail in the background when it is closed", preference: \.opensMailInBackground)
            }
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
            Text("School domains")
        } footer: {
            Text("Mail written by people at these domains counts as important. If teachers and students have different domains, choose who uses each one. Otherwise First Bell can only guess.")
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

private struct AlertSettings: View {
    var body: some View {
        Form {
            Section {
                PreferenceToggle(title: "New assignments", preference: \.newAssignmentAlerts)
                PreferenceToggle(title: "Due soon or missing work", preference: \.dueSoonAlerts)
                PreferenceToggle(title: "Returned work and grades", preference: \.workReturnedAlerts)
                PreferenceToggle(title: "Comments and announcements", preference: \.teacherCommentAlerts)
            } footer: {
                Text("Automatic receipts for submitted work are always skipped. You can find them in the Skipped list.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct RuleSettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                if model.rules.isEmpty {
                    Text("You have no rules. Choose Not important on a mail to make one.")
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
                        Text("Choose This is a teacher on a mail to add its sender.")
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
            LabeledContent("Now in use") { Text(model.summaryMode.title) }
            Text(model.summaryMode.explanation)
                .foregroundStyle(.secondary)
            PreferenceToggle(title: "Use Apple Intelligence when available", preference: \.usesModel)
            Picker("Language of summaries", selection: Binding(
                get: { model.preferences.summaryLanguage },
                set: { language in model.changePreferences { $0.summaryLanguage = language } }
            )) {
                Text("Same as this Mac").tag(String?.none)
                Text(verbatim: "English").tag(String?.some("en"))
                Text(verbatim: "T\u{00FC}rk\u{00E7}e").tag(String?.some("tr"))
            }
        } header: {
            Text("Summaries")
        } footer: {
            Text("Changes apply to new mail. Without Apple Intelligence, the sentence stays in the language of the mail.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
