import BellCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            MailSettings()
                .tabItem { Label("Mail", systemImage: "envelope") }
            AlertSettings()
                .tabItem { Label("School alerts", systemImage: "graduationcap") }
            RuleSettings()
                .tabItem { Label("Rules", systemImage: "list.bullet") }
            SummarySettings()
                .tabItem { Label("Summaries", systemImage: "text.alignleft") }
        }
        .frame(width: 520, height: 460)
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

private struct MailSettings: View {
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
                RemovableLine(text: domain) { model.changePreferences { $0.schoolDomains.removeAll { $0 == domain } } }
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
            Text("Mail written by people at these domains counts as important. First Bell cannot always tell teachers and students apart.")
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

private struct DomainSuggestion: View {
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
            Button("Remove", systemImage: "minus.circle", action: remove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("Remove \(text)"))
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

private struct RuleSettings: View {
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
        .formStyle(.grouped)
    }
}

private struct SummarySettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                LabeledContent("Now in use") { Text(model.summaryMode.title) }
                Text(model.summaryMode.explanation)
                    .foregroundStyle(.secondary)
            }
            Section {
                PreferenceToggle(title: "Use Apple Intelligence when available", preference: \.usesModel)
                Picker("Language of summaries", selection: Binding(
                    get: { model.preferences.summaryLanguage },
                    set: { language in model.changePreferences { $0.summaryLanguage = language } }
                )) {
                    Text("Same as this Mac").tag(String?.none)
                    Text(verbatim: "English").tag(String?.some("en"))
                    Text(verbatim: "T\u{00FC}rk\u{00E7}e").tag(String?.some("tr"))
                }
            } footer: {
                Text("Changes apply to new mail. Without Apple Intelligence, the sentence stays in the language of the mail.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
