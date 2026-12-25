import BellCore
import SwiftUI

struct PopoverView: View {
    @Environment(BellModel.self) private var model
    @State private var contentHeight: CGFloat = 200

    private static let maximumHeight: CGFloat = 540

    var body: some View {
        VStack(spacing: 0) {
            PopoverHeader(now: model.now, board: model.board, isReady: model.phase == .ready)
            Divider()
            ScrollView {
                PopoverContent()
                    .padding(16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, Self.maximumHeight))
            Divider()
            PopoverFooter(lastUpdated: model.lastUpdated, now: model.now, isRefreshing: model.isRefreshing)
        }
        .frame(width: 380)
        .onAppear { model.popoverOpened() }
    }
}

private struct PopoverHeader: View {
    let now: Date
    let board: MailBoard
    let isReady: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if !board.isEmpty {
                HStack(spacing: 6) {
                    Text("\(board.important.count + board.dueSoon.count) important")
                    if !board.dueSoon.isEmpty {
                        Text(verbatim: "\u{00B7}").accessibilityHidden(true)
                        Text("\(board.dueSoon.count) due soon")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            } else if isReady {
                Text("Nothing important today")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct PopoverContent: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.couldNotSave {
                NoticeLine(systemImage: "exclamationmark.triangle", text: "Your last change could not be saved.")
            }
            if model.phase != .ready, model.phase != .starting {
                PhaseNotice(phase: model.phase)
            }
            if !model.failedAccounts.isEmpty {
                NoticeLine(systemImage: "clock.arrow.circlepath", text: "Could not finish reading \(model.failedAccounts.formatted(.list(type: .and))). First Bell will try again next time.")
            }
            if model.keeperProblem != nil { KeeperNotice() }
            if model.offersNotifications { NotificationOffer() }
            if let version = model.updater.availableVersion { UpdateNotice(version: version) }
            if model.board.isEmpty {
                if model.phase == .ready { CalmView() }
                if model.phase == .starting { LoadingView() }
            } else {
                BoardView(board: model.board)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        if !board.important.isEmpty { MailSection(title: "Important mail", mails: board.important) }
        if !board.maybe.isEmpty { MaybeSection(mails: board.maybe) }
        if !board.security.isEmpty { SecurityLines(items: board.security) }
    }
}

struct MailSection: View {
    let title: LocalizedStringResource
    let mails: [MailWithDeadline]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: title)
            ForEach(mails) { mail in
                if mail.item.isOwnDeadline { OwnDeadlineRow(mail: mail) } else { MailRow(mail: mail) }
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

private struct MaybeSection: View {
    let mails: [MailWithDeadline]
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(mails) { MailRow(mail: $0) }
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 6) {
                SectionTitle(title: "Maybe")
                Text(mails.count, format: .number)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .togglesOnClick($isOpen)
        }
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
            Text("Nothing important today")
                .font(.headline)
            Text("You are up to date. Enjoy your day.")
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
            Text("Reading your recent mail")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

private struct PopoverFooter: View {
    let lastUpdated: Date?
    let now: Date
    let isRefreshing: Bool
    @Environment(BellModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 10) {
            if isRefreshing {
                Text("Reading mail")
            } else if let lastUpdated {
                Text("Updated \(lastUpdated, format: updatedFormat(lastUpdated))")
            }
            Spacer()
            if isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
            } else {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.refresh(asking: model.phase == .notAsked) }
                }
                .keyboardShortcut("r")
                .help("Refresh")
            }
            Menu("More", systemImage: "ellipsis.circle") {
                Button("Open First Bell") { model.show(.today) }
                    .keyboardShortcut("o")
                Button("Deadlines") { model.show(.deadlines) }
                Button("History") { model.show(.history) }
                Button("Skipped mail") { model.show(.skipped) }
                Divider()
                Button("Add deadline\u{2026}") { model.newDeadline() }
                Divider()
                if !model.setup.isFinished {
                    Button("Finish setup") { model.openSetup() }
                }
                Button("Help") { model.openHelp() }
                Button("Settings\u{2026}") {
                    openSettings()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                    .keyboardShortcut(",")
                Divider()
                Button("Quit First Bell") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .menuStyle(.button)
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func updatedFormat(_ date: Date) -> Date.FormatStyle {
        Calendar.current.isDate(date, inSameDayAs: now) ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute()
    }
}
