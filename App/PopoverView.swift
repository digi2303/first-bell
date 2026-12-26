import BellCore
import SwiftUI

struct PopoverView: View {
    @Environment(BellModel.self) private var model
    @State private var contentHeight: CGFloat = 200

    private static let maximumHeight: CGFloat = 600

    var body: some View {
        VStack(spacing: 0) {
            PopoverHeader(now: model.now, lastUpdated: model.lastUpdated)
            Divider()
            ScrollView {
                PopoverContent()
                    .padding(16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, Self.maximumHeight))
            Divider()
            PopoverFooter()
        }
        .frame(width: 380)
        .onAppear { model.popoverOpened() }
    }
}

private struct PopoverHeader: View {
    let now: Date
    let lastUpdated: Date?
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                status
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if model.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            } else {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.refresh(asking: true) }
                }
                .keyboardShortcut("r")
                .help("Refresh")
            }
            Button("Add deadline", systemImage: "plus") { model.newDeadline() }
                .keyboardShortcut("n")
                .help("Add deadline")
        }
        .buttonStyle(QuietIconStyle())
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
    }

    @ViewBuilder private var status: some View {
        if model.isRefreshing {
            Text("Checking mail\u{2026}")
        } else if let lastUpdated {
            Text("Updated \(lastUpdated, format: format(lastUpdated))")
        }
    }

    private func format(_ date: Date) -> Date.FormatStyle {
        Calendar.current.isDate(date, inSameDayAs: now) ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute()
    }
}

struct PopoverContent: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if model.couldNotSave {
                NoticeLine(systemImage: "exclamationmark.triangle", text: "Your last change couldn\u{2019}t be saved.")
            }
            if !model.setup.isFinished, model.phase != .starting { SetupReminder() }
            if model.phase != .ready, model.phase != .starting {
                PhaseNotice(phase: model.phase)
            }
            if !model.failedAccounts.isEmpty {
                NoticeLine(systemImage: "clock.arrow.circlepath", text: "Couldn\u{2019}t read everything in \(model.failedAccounts.formatted(.list(type: .and))). First Bell will try again at the next refresh.")
            }
            if model.keeperProblem != nil { KeeperNotice() }
            if model.offersNotifications { NotificationOffer() }
            if let version = model.updater.availableVersion { UpdateNotice(version: version) }
            if model.board.isEmpty {
                if model.phase == .ready || (model.phase == .mailClosed && model.lastUpdated != nil) { CalmView() }
                if model.phase == .starting { LoadingView() }
            } else {
                BoardView(board: model.board)
            }
            if !model.board.done.isEmpty { FoldedSection(title: "Completed", mails: model.board.done) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SetupReminder: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack {
            Label("Setup isn\u{2019}t finished yet", systemImage: "list.bullet.clipboard")
            Spacer()
            Button("Finish setup") { model.openSetup() }
        }
    }
}

private struct UpdateNotice: View {
    let version: String
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack {
            Label("First Bell \(version) is available", systemImage: "arrow.down.circle")
            Spacer()
            Button("Show") { model.updater.check() }
        }
    }
}

private struct BoardView: View {
    let board: MailBoard

    var body: some View {
        if !board.dueSoon.isEmpty { MailSection(title: "Due soon", mails: board.dueSoon) }
        if !board.important.isEmpty { MailSection(title: "Important mail", mails: board.important, offersMarkingAll: true) }
        if !board.maybe.isEmpty { FoldedSection(title: "Maybe important", mails: board.maybe) }
        if !board.security.isEmpty { SecurityLines(items: board.security) }
    }
}

struct MailSection: View {
    let title: LocalizedStringResource
    let mails: [MailWithDeadline]
    var offersMarkingAll = false
    @Environment(BellModel.self) private var model

    private var withoutDeadline: [MailItem] { mails.filter { $0.deadline == nil }.map(\.item) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: title)
                if offersMarkingAll, withoutDeadline.count > 1 {
                    Spacer()
                    Button("Mark all as done") { model.setDone(true, mails: withoutDeadline) }
                        .buttonStyle(.link)
                        .font(.subheadline)
                        .help("Mails with a deadline stay on the list.")
                }
            }
            MailRows(mails: mails)
        }
    }
}

private struct MailRows: View {
    let mails: [MailWithDeadline]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(mails) { mail in
                VStack(alignment: .leading, spacing: 10) {
                    if mail.id != mails.first?.id { Divider().padding(.leading, 28) }
                    if mail.item.isOwnDeadline { OwnDeadlineRow(mail: mail) } else { MailRow(mail: mail) }
                }
            }
        }
    }
}

struct SectionTitle: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct FoldedSection: View {
    let title: LocalizedStringResource
    let mails: [MailWithDeadline]
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            MailRows(mails: mails)
                .padding(.top, 10)
        } label: {
            HStack(spacing: 6) {
                SectionTitle(title: title)
                Text(mails.count, format: .number)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .disclosureGroupStyle(QuietFoldStyle())
    }
}

private struct SecurityLines: View {
    let items: [MailItem]
    @Environment(BellModel.self) private var model

    private var senders: [String] {
        var seen = Set<String>()
        return items.map(\.displaySender).filter { seen.insert($0).inserted }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            DoneButton(isDone: false) { model.setDone(true, mails: items) }
                .frame(width: 20)
            Label {
                Text("Security notice from \(senders.formatted(.list(type: .and)))")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if let newest = items.first, model.canOpen(newest.messageID) {
                Button("Open") { model.open(newest.messageID) }
                    .buttonStyle(.link)
                    .accessibilityLabel(Text("Open in Mail"))
            }
        }
    }
}

private struct CalmView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(.largeTitle, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Nothing important right now")
                .font(.headline)
            Text("You\u{2019}re all caught up. Enjoy your day!")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .accessibilityElement(children: .combine)
    }
}

private struct LoadingView: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("Checking your mail\u{2026}")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

private struct PopoverFooter: View {
    @Environment(BellModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Open First Bell") { model.show(.today) }
            .buttonStyle(MenuRowStyle())
            .keyboardShortcut("o")
            .padding(6)
            .background { shortcuts }
    }

    private var shortcuts: some View {
        Group {
            Button("Settings\u{2026}") { openSettings.inFront() }
                .keyboardShortcut(",")
            Button("Quit First Bell") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension OpenSettingsAction {
    @MainActor func inFront() {
        self()
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
