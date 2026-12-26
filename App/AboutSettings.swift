import SwiftUI

struct PrivacySettings: View {
    @Environment(BellModel.self) private var model
    @State private var isAsking = false

    var body: some View {
        Form {
            Section {
                Text("First Bell saves senders, subjects, short summaries, dates, your rules and your briefs. It doesn\u{2019}t save the full text of your mail and never sends any of this anywhere. It only goes online to check for updates.")
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("Saved on this Mac") {
                    Button("Show in Finder") { model.showDataFolder() }.disabled(model.isDemo)
                }
                Picker("Keep briefs for", selection: Binding(
                    get: { model.briefPreferences.historyDays },
                    set: { days in model.changeBriefPreferences { $0.historyDays = days } }
                )) {
                    ForEach([30, 90, 180, 365], id: \.self) { Text("\($0) days").tag($0) }
                }
            } header: {
                Text("What First Bell saves")
            }
            Section {
                LabeledContent("Delete everything") {
                    Button("Delete\u{2026}", role: .destructive) { isAsking = true }
                        .disabled(model.isDeleting)
                }
            } footer: {
                Text("Your mail stays as it is, and so does anything you added to Reminders or Calendar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Delete everything First Bell has saved?", isPresented: $isAsking) {
            Button("Delete everything", role: .destructive) { Task { await model.deleteEverything() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes all summaries, deadlines, briefs, rules and settings from this Mac. You can\u{2019}t undo it, and you\u{2019}ll go through setup again.")
        }
    }
}

struct AboutSettings: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "First Bell").font(.title2.weight(.semibold))
                        Text("Version \(model.appVersion)").foregroundStyle(.secondary)
                        Text("Made by \("Ege Kahveci")").foregroundStyle(.secondary)
                    }
                }
                Text("First Bell isn\u{2019}t affiliated with any school or with Apple.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Check for updates automatically", isOn: Binding(get: { model.updater.checksAutomatically }, set: { model.updater.setChecksAutomatically($0) }))
                    .disabled(model.isDemo)
                LabeledContent("Updates") {
                    Button("Check now") { model.updater.check() }
                        .disabled(!model.updater.canCheck)
                }
            }
            Section {
                if let website = WebAddress.website { Link("Website", destination: website) }
                if let source = WebAddress.source { Link("Source code", destination: source) }
            }
            Section {
                LicenseRow(name: "GRDB.swift", file: "GRDB")
                LicenseRow(name: "Sparkle", file: "Sparkle")
            } header: {
                Text("Open source software in First Bell")
            }
        }
        .formStyle(.grouped)
    }
}

private struct LicenseRow: View {
    let name: String
    let file: String
    @State private var isOpen = false

    private var text: String {
        Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            Text(verbatim: text)
                .font(.callout)
                .textSelection(.enabled)
        } label: {
            FoldTitle(title: Text(verbatim: name), isOpen: $isOpen)
        }
    }
}
