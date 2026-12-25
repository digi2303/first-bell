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
                case .remindersDenied: NoticeLine(systemImage: "hand.raised", text: "First Bell may not use Reminders. You can allow it in System Settings.")
                case .calendarDenied: NoticeLine(systemImage: "hand.raised", text: "First Bell may not add to Calendar. You can allow it in System Settings.")
                case .failed: NoticeLine(systemImage: "exclamationmark.triangle", text: "The deadline could not be added. Please try again.")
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
            Label("Get a notification when a brief is ready?", systemImage: "bell.badge")
                .font(.callout.weight(.medium))
            HStack {
                Button("Turn on") { model.askForNotifications() }
                    .buttonStyle(.borderedProminent)
                Button("No thanks") { model.changeBriefPreferences { $0.hidesNotificationOffer = true } }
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
            NoticeCard(systemImage: "envelope", title: "Connect Apple Mail", text: "First Bell reads your recent mail in Apple Mail and shows what matters. It never sends, changes or deletes anything. Your Mac will ask for permission.") {
                Button("Connect Mail") { Task { await model.refresh(asking: true) } }
                    .buttonStyle(.borderedProminent)
            }
        case .denied:
            NoticeCard(systemImage: "hand.raised", title: "Permission is missing", text: "Open Automation in System Settings and switch on Mail under First Bell. Then try again.") {
                Button("Open System Settings") { model.openAutomationSettings() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .mailClosed:
            NoticeCard(systemImage: "envelope", title: "Mail is closed", text: "Open Mail to see new messages. In Settings you can let First Bell open it quietly in the background.") {
                Button("Open Mail") { model.openMailApp() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .mailMissing:
            NoticeCard(systemImage: "envelope", title: "Apple Mail was not found", text: "First Bell needs the Mail app that comes with your Mac.") {
                TryAgainButton()
            }
        case .noAccounts:
            NoticeCard(systemImage: "person.crop.circle.badge.plus", title: "Mail has no account yet", text: "Add your account in Mail. In Mail, choose Mail, then Add Account, and sign in. If your school blocks this, please ask its IT staff.") {
                Button("Open Mail") { model.openMailApp() }
                    .buttonStyle(.borderedProminent)
                TryAgainButton()
            }
        case .notResponding:
            NoticeCard(systemImage: "hourglass", title: "Mail is not answering", text: "Mail may be busy with new messages. Try again in a minute.") {
                TryAgainButton()
            }
        case .storageFailed:
            NoticeCard(systemImage: "externaldrive.badge.exclamationmark", title: "First Bell cannot open its data", text: "Check that your Mac has free space, then quit and open First Bell again.") {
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
