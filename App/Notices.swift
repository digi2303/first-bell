import SwiftUI

struct NoticeLine: View {
    let systemImage: String
    let text: LocalizedStringResource

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

struct KeeperNotice: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        if let problem = model.keeperProblem {
            VStack(alignment: .leading, spacing: 6) {
                switch problem {
                case .remindersDenied: NoticeLine(systemImage: "hand.raised", text: "First Bell doesn\u{2019}t have access to Reminders. You can allow it in System Settings.")
                case .calendarDenied: NoticeLine(systemImage: "hand.raised", text: "First Bell doesn\u{2019}t have access to Calendar. You can allow it in System Settings.")
                case .failed: NoticeLine(systemImage: "exclamationmark.triangle", text: "The deadline couldn\u{2019}t be added. Try again.")
                }
                HStack {
                    if problem != .failed {
                        Button("Open System Settings") { model.openKeeperSettings(problem) }
                    }
                    Button("Close") { model.dismissKeeperProblem() }
                }
                .controlSize(.small)
            }
        }
    }
}

struct NotificationOffer: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Want a notification when your brief is ready?", systemImage: "bell.badge")
                .font(.callout.weight(.medium))
            HStack {
                Button("Turn on") { model.askForNotifications() }
                    .buttonStyle(.borderedProminent)
                Button("Not now") { model.changeBriefPreferences { $0.hidesNotificationOffer = true } }
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }
}

struct PhaseNotice: View {
    let phase: BellModel.Phase
    @Environment(BellModel.self) private var model

    var body: some View {
        switch phase {
        case .starting, .ready:
            EmptyView()
        case .notAsked:
            NoticeCard(systemImage: "envelope", title: "Connect Apple Mail", text: "First Bell looks through your recent mail and picks out what\u{2019}s important. It never sends, changes or deletes anything. Your Mac will ask you for permission.") {
                Button("Connect Mail") { Task { await model.refresh(asking: true) } }
                    .buttonStyle(.borderedProminent)
            }
        case .denied:
            NoticeCard(systemImage: "hand.raised", title: "First Bell can\u{2019}t read your mail", text: "In System Settings, open Automation and turn on Mail under First Bell. Then try again.") {
                Button("Open System Settings") { model.openAutomationSettings() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .mailClosed:
            NoticeCard(systemImage: "envelope", title: "Mail is closed", text: "Open Mail to get new messages. If you like, First Bell can open it in the background for you. You\u{2019}ll find that in Settings > Mail.") {
                Button("Open Mail") { model.openMailApp() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .mailMissing:
            NoticeCard(systemImage: "envelope", title: "Can\u{2019}t find Apple Mail", text: "First Bell works with the Mail app that comes with your Mac.") {
                TryAgainButton()
            }
        case .noAccounts:
            NoticeCard(systemImage: "person.crop.circle.badge.plus", title: "There\u{2019}s no account in Mail yet", text: "Open Mail, choose Mail > Add Account and sign in. If your school doesn\u{2019}t allow this, ask its IT team.") {
                Button("Open Mail") { model.openMailApp() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .notResponding:
            NoticeCard(systemImage: "hourglass", title: "Mail isn\u{2019}t responding", text: "It may be busy getting new mail. Try again in a minute.") {
                TryAgainButton()
            }
        case .storageFailed:
            NoticeCard(systemImage: "externaldrive.badge.exclamationmark", title: "First Bell can\u{2019}t open its data", text: "Make sure your Mac has some free space, then quit First Bell and open it again.") {
                EmptyView()
            }
        }
    }
}

private struct TryAgainButton: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Button("Try again") { Task { await model.refresh(asking: true) } }
            .disabled(model.isRefreshing)
    }
}

private struct NoticeCard<Actions: View>: View {
    let systemImage: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.headline)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack { actions }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
