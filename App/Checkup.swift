import BellCore
import BellSummary
import ServiceManagement
import SwiftUI

struct CheckupLine: Identifiable, Equatable {
    enum Topic: Hashable {
        case mail
        case accounts
        case storage
        case summaries
        case briefs
        case notifications
        case login
        case reminders
        case calendar
    }

    enum State {
        case good
        case optional
        case problem
    }

    enum Fix {
        case automationSettings
        case openMail
        case notificationSettings
        case allowNotifications
        case turnOnLogin
        case loginSettings
        case reminderSettings
        case calendarSettings
    }

    let topic: Topic
    let state: State
    let detail: LocalizedStringResource
    var fix: Fix?

    var id: Topic { topic }
}

struct CheckupContext {
    let phase: BellModel.Phase
    let accounts: [MailAccount]
    let summaryMode: SummaryMode
    let briefPreferences: BriefPreferences
    let notifications: Notifier.Permission
    let login: SMAppService.Status
    let reminders: KeeperAccess
    let calendar: KeeperAccess

    func lines(isStorageSound: Bool) -> [CheckupLine] {
        var lines = [mail]
        if phase == .ready { lines.append(accountLine) }
        lines.append(CheckupLine(
            topic: .storage, state: isStorageSound ? .good : .problem,
            detail: isStorageSound ? "First Bell can save its data." : "First Bell cannot save its data. Check that your Mac has free space, then quit and open First Bell again."
        ))
        lines.append(CheckupLine(topic: .summaries, state: summaryMode == .model ? .good : .optional, detail: summaryMode.explanation))
        lines.append(briefs)
        lines.append(notificationLine)
        lines.append(loginLine)
        if briefPreferences.offersReminders { lines.append(keeperLine(.reminders, access: reminders, fix: .reminderSettings)) }
        if briefPreferences.offersCalendar { lines.append(keeperLine(.calendar, access: calendar, fix: .calendarSettings)) }
        return lines
    }

    private var mail: CheckupLine {
        switch phase {
        case .ready: CheckupLine(topic: .mail, state: .good, detail: "First Bell can read Mail.")
        case .denied: CheckupLine(topic: .mail, state: .problem, detail: "Open Automation in System Settings and switch on Mail under First Bell. Then try again.", fix: .automationSettings)
        case .mailClosed: CheckupLine(topic: .mail, state: .problem, detail: "Mail is closed", fix: .openMail)
        case .mailMissing: CheckupLine(topic: .mail, state: .problem, detail: "First Bell needs the Mail app that comes with your Mac.")
        case .noAccounts: CheckupLine(topic: .mail, state: .problem, detail: "Add your account in Mail. In Mail, choose Mail, then Add Account, and sign in. If your school blocks this, please ask its IT staff.", fix: .openMail)
        case .notResponding: CheckupLine(topic: .mail, state: .problem, detail: "Mail may be busy with new messages. Try again in a minute.")
        case .storageFailed: CheckupLine(topic: .mail, state: .problem, detail: "Mail could not be read because First Bell cannot open its data.")
        case .starting, .notAsked: CheckupLine(topic: .mail, state: .problem, detail: "Mail is not connected yet. Run the check again and allow access when your Mac asks.")
        }
    }

    private var accountLine: CheckupLine {
        let failed = accounts.filter(\.lastReadFailed).map(\.name)
        if accounts.isEmpty {
            return CheckupLine(topic: .accounts, state: .problem, detail: "All accounts are switched off. Turn one on in Settings under Mail.")
        }
        if failed.isEmpty { return CheckupLine(topic: .accounts, state: .good, detail: "All accounts were read: \(accounts.count)") }
        return CheckupLine(topic: .accounts, state: .problem, detail: "Could not finish reading \(failed.formatted(.list(type: .and))). First Bell will try again next time.", fix: .openMail)
    }

    private var briefs: CheckupLine {
        guard let next = BriefSchedule(briefPreferences, calendar: .autoupdatingCurrent).next(after: .now) else {
            return CheckupLine(topic: .briefs, state: .optional, detail: "All daily briefs are switched off. You can turn them on in Settings under Briefs.")
        }
        return CheckupLine(topic: .briefs, state: .good, detail: "Next brief: \(next.date.formatted(.dateTime.weekday(.wide).hour().minute()))")
    }

    private var notificationLine: CheckupLine {
        switch notifications {
        case .allowed: CheckupLine(topic: .notifications, state: .good, detail: "Notifications are allowed.")
        case .denied: CheckupLine(topic: .notifications, state: .optional, detail: "Notifications are off for First Bell", fix: .notificationSettings)
        case .notAsked, .unknown: CheckupLine(topic: .notifications, state: .optional, detail: "Notifications are not turned on yet.", fix: .allowNotifications)
        }
    }

    private var loginLine: CheckupLine {
        switch login {
        case .enabled: CheckupLine(topic: .login, state: .good, detail: "First Bell opens when you log in.")
        case .requiresApproval: CheckupLine(topic: .login, state: .problem, detail: "Please allow First Bell in System Settings under Login Items.", fix: .loginSettings)
        default: CheckupLine(topic: .login, state: .optional, detail: "First Bell does not open by itself. Briefs are only prepared while it is open.", fix: .turnOnLogin)
        }
    }

    private func keeperLine(_ topic: CheckupLine.Topic, access: KeeperAccess, fix: CheckupLine.Fix) -> CheckupLine {
        switch access {
        case .allowed: CheckupLine(topic: topic, state: .good, detail: "First Bell can add deadlines.")
        case .notAsked: CheckupLine(topic: topic, state: .optional, detail: "Your Mac asks for permission when you add the first deadline.")
        case .denied: CheckupLine(topic: topic, state: .problem, detail: "First Bell is not allowed to add deadlines.", fix: fix)
        }
    }
}

extension CheckupLine.Topic {
    var title: LocalizedStringResource {
        switch self {
        case .mail: "Mail"
        case .accounts: "Accounts"
        case .storage: "Storage"
        case .summaries: "Summaries"
        case .briefs: "Briefs"
        case .notifications: "Notifications"
        case .login: "Open at login"
        case .reminders: "Reminders"
        case .calendar: "Calendar"
        }
    }
}

struct CheckupList: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(model.checkup) { CheckupRow(line: $0) }
        }
    }
}

private struct CheckupRow: View {
    let line: CheckupLine
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .accessibilityLabel(Text(stateTitle))
            VStack(alignment: .leading, spacing: 2) {
                Text(line.topic.title).font(.callout.weight(.semibold))
                Text(line.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if let fix = line.fix {
                Button { model.apply(fix) } label: { Text(fix.title) }
                    .controlSize(.small)
            }
        }
    }

    private var symbol: String {
        switch line.state {
        case .good: "checkmark.circle.fill"
        case .optional: "minus.circle"
        case .problem: "exclamationmark.triangle.fill"
        }
    }

    private var color: AnyShapeStyle {
        switch line.state {
        case .good: AnyShapeStyle(.green)
        case .optional: AnyShapeStyle(.secondary)
        case .problem: AnyShapeStyle(.orange)
        }
    }

    private var stateTitle: LocalizedStringResource {
        switch line.state {
        case .good: "Works"
        case .optional: "Optional"
        case .problem: "Needs attention"
        }
    }
}

extension CheckupLine.Fix {
    var title: LocalizedStringResource {
        switch self {
        case .openMail: "Open Mail"
        case .allowNotifications, .turnOnLogin: "Turn on"
        case .automationSettings, .notificationSettings, .loginSettings, .reminderSettings, .calendarSettings: "Open System Settings"
        }
    }
}
