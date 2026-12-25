import BellCore
import SwiftUI

extension BellModel.Section {
    var title: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .deadlines: "Deadlines"
        case .history: "History"
        case .skipped: "Skipped"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "sun.max"
        case .deadlines: "calendar"
        case .history: "clock.arrow.circlepath"
        case .skipped: "tray"
        }
    }
}

struct MainView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        NavigationSplitView {
            List(BellModel.Section.allCases, id: \.self, selection: Binding(get: { model.section }, set: { if let section = $0 { model.section = section } })) { section in
                Label(section.title, systemImage: section.systemImage)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            detail
                .navigationTitle(Text(model.section.title))
                .toolbar {
                    ToolbarItem {
                        Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh(asking: model.phase == .notAsked) } }
                            .keyboardShortcut("r")
                            .disabled(model.isRefreshing)
                            .help("Refresh")
                    }
                    ToolbarItem {
                        Button("Help", systemImage: "questionmark.circle") { model.openHelp() }
                            .help("Help")
                    }
                }
        }
        .frame(minWidth: 620, minHeight: 400)
        .onAppear { model.popoverOpened() }
    }

    @ViewBuilder private var detail: some View {
        switch model.section {
        case .today: Page { PopoverContent() }
        case .deadlines: DeadlinesView()
        case .history: HistoryView()
        case .skipped: SkippedView()
        }
    }
}

private struct Page<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: 620, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct DeadlinesView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.deadlines.isEmpty, model.unclearDeadlines.isEmpty, model.doneDeadlines.isEmpty {
            ContentUnavailableView("No deadlines", systemImage: "calendar", description: Text("Dates that First Bell finds in important mail appear here."))
        } else {
            Page {
                VStack(alignment: .leading, spacing: 22) {
                    if model.keeperProblem != nil { KeeperNotice() }
                    if !model.deadlines.isEmpty { MailSection(title: "Open deadlines", mails: model.deadlines) }
                    if !model.unclearDeadlines.isEmpty { MailSection(title: "Date not clear", mails: model.unclearDeadlines) }
                    if !model.doneDeadlines.isEmpty { MailSection(title: "Finished", mails: model.doneDeadlines) }
                }
            }
        }
    }
}

private struct HistoryView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        if model.briefs.isEmpty {
            ContentUnavailableView("No briefs yet", systemImage: "clock.arrow.circlepath", description: Text("Your morning, after school and evening briefs are kept here."))
        } else {
            ScrollViewReader { reader in
                Page {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(model.briefs) { brief in
                            BriefCard(brief: brief, isInitiallyOpen: brief.id == model.openBriefID || brief.id == model.briefs.first?.id)
                        }
                    }
                }
                .onChange(of: model.openBriefID, initial: true) { _, id in
                    if let id { reader.scrollTo(id, anchor: .top) }
                }
            }
        }
    }
}

private struct BriefCard: View {
    let brief: Brief
    @State private var isOpen: Bool
    @Environment(BellModel.self) private var model

    init(brief: Brief, isInitiallyOpen: Bool) {
        self.brief = brief
        _isOpen = State(initialValue: isInitiallyOpen)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            BriefBody(brief: brief)
                .padding(.top, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                Text(brief.kind.title).font(.headline)
                Spacer()
                Text(brief.scheduledAt, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .togglesOnClick($isOpen)
        }
        .padding(14)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .onChange(of: model.openBriefID) { _, id in
            if id == brief.id { isOpen = true }
        }
    }
}

struct BriefBody: View {
    let brief: Brief

    private var content: BriefContent { brief.content }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if content.isMailMissing {
                NoticeLine(systemImage: "envelope.badge.shield.half.filled", text: "Mail could not be read for this brief.")
            }
            if !content.failedAccounts.isEmpty {
                NoticeLine(systemImage: "clock.arrow.circlepath", text: "Not fully read: \(content.failedAccounts.formatted(.list(type: .and)))")
            }
            if content.isEmpty, !content.isMailMissing {
                Text(brief.kind == .weeklyRecap ? LocalizedStringResource("A quiet week. There was no important mail or deadline.") : LocalizedStringResource("Nothing new in this brief."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(content.sections) { section in
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: section.topic.title)
                    ForEach(section.entries) { BriefLine(entry: $0) }
                    if let more = section.moreCount {
                        Text("And \(more) more")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct BriefLine: View {
    let entry: BriefEntry
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.sender).font(.callout.weight(.semibold))
                Text(entry.text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                if let original = entry.dueText {
                    Label(DueText.text(entry.due, original: original, isRelative: false), systemImage: "calendar")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if model.canOpen(entry.messageID) {
                Button("Open") { model.open(entry.messageID) }
                    .buttonStyle(.link)
                    .accessibilityLabel(Text("Open in Mail"))
            }
        }
    }
}

extension View {
    func togglesOnClick(_ isOpen: Binding<Bool>) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .onTapGesture { isOpen.wrappedValue.toggle() }
    }
}
