import SwiftUI

struct PrivacySettings: View {
    @Environment(BellModel.self) private var model
    @State private var isAsking = false

    var body: some View {
        Form {
            Section {
                Text("First Bell saves senders, subjects, short summaries, dates, your rules and your briefs. It does not save the full text of your mail, and it does not send anything.")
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
    @State private var showsLicense = false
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
                        Text("Made by \("digi")").foregroundStyle(.secondary)
                    }
                }
                Text("First Bell is not connected to any school or to Apple.")
                    .foregroundStyle(.secondary)
            }
            Section {
                DisclosureGroup(isExpanded: $showsLicense) {
                    Text(verbatim: Self.databaseLicense)
                        .font(.callout)
                        .textSelection(.enabled)
                } label: {
                    Text(verbatim: "GRDB.swift").togglesOnClick($showsLicense)
                }
            } header: {
                Text("Open source software used")
            }
        }
        .formStyle(.grouped)
    }

    private static let databaseLicense = """
    Copyright (C) 2015-2025 Gwendal Roué

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}
