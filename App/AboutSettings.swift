import SwiftUI

struct PrivacySettings: View {
    @Environment(BellModel.self) private var model
    @State private var isAsking = false

    var body: some View {
        Form {
            Section {
                Text("First Bell saves senders, subjects, short summaries, dates, your rules and your briefs. It does not save the full text of your mail, and it does not send any of it. The app only connects to the internet to look for updates.")
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("Saved on this Mac") {
                    Button("Show in Finder") { model.showDataFolder() }.disabled(model.isDemo)
                }
                Picker("Keep history for", selection: Binding(
                    get: { model.briefPreferences.historyDays },
                    set: { days in model.changeBriefPreferences { $0.historyDays = days } }
                )) {
                    ForEach([30, 90, 180, 365], id: \.self) { Text("\($0) days").tag($0) }
                }
            } header: {
                Text("Your data")
            }
            Section {
                LabeledContent("Delete everything") {
                    Button("Delete\u{2026}", role: .destructive) { isAsking = true }
                        .disabled(model.isDeleting)
                }
            } footer: {
                Text("Your mail in Apple Mail is not touched. Entries you added to Reminders or Calendar stay there.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Delete all First Bell data?", isPresented: $isAsking) {
            Button("Delete everything", role: .destructive) { Task { await model.deleteEverything() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all summaries, deadlines, briefs, rules and settings from this Mac. It cannot be undone. Setup starts again.")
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
                Text("First Bell is not connected to any school or to Apple.")
                    .foregroundStyle(.secondary)
                if let website = WebAddress.website { Link("Website", destination: website) }
                if let source = WebAddress.source { Link("Source code", destination: source) }
            }
            Section {
                LicenseRow(name: "GRDB.swift", file: "GRDB")
                LicenseRow(name: "Sparkle", file: "Sparkle")
            } header: {
                Text("Open source software used")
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
            Text(verbatim: name).togglesOnClick($isOpen)
        }
    }
}
