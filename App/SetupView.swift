import BellCore
import SwiftUI

extension SetupStep {
    var title: LocalizedStringResource {
        switch self {
        case .welcome: "Welcome"
        case .mail: "Your mail"
        case .firstBrief: "Your first brief"
        case .extras: "Almost done"
        }
    }

    var systemImage: String {
        switch self {
        case .welcome: "hand.wave"
        case .mail: "envelope"
        case .firstBrief: "sun.max"
        case .extras: "bell.badge"
        }
    }
}

struct SetupView: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            StepList()
                .frame(width: 210)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(.quaternary.opacity(0.3))
            Divider()
            VStack(spacing: 0) {
                ScrollView {
                    SetupPage(step: model.setup.step)
                        .padding(28)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(model.setup.step)
                Divider()
                SetupButtons(step: model.setup.step)
            }
        }
        .frame(width: 720, height: 520)
        .task { await model.checkNotifications() }
        .onAppear { model.loginItem.check() }
    }
}

private struct StepList: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SetupStep.allCases, id: \.self) { step in
                StepButton(step: step, isCurrent: step == model.setup.step, isDone: model.setupFacts.isDone(step))
            }
        }
        .padding(12)
    }
}

private struct StepButton: View {
    let step: SetupStep
    let isCurrent: Bool
    let isDone: Bool
    @Environment(BellModel.self) private var model

    var body: some View {
        Button { model.goTo(step) } label: {
            HStack(spacing: 8) {
                Image(systemName: step.systemImage)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(step.title)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                }
            }
            .fontWeight(isCurrent ? .semibold : .regular)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isCurrent ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("step-\(step.rawValue)")
        .accessibilityValue(step == .welcome ? Text(verbatim: "") : isDone ? Text("Done") : Text("Not done yet"))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct SetupPage: View {
    let step: SetupStep

    var body: some View {
        switch step {
        case .welcome: WelcomePage()
        case .mail: MailPage()
        case .firstBrief: FirstBriefPage()
        case .extras: ExtrasPage()
        }
    }
}

private struct PageTitle: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.title.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct WelcomePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    PageTitle(title: "Welcome to First Bell")
                    Text("Your important school mail, kept short.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                WelcomePoint(systemImage: "envelope.open", title: "Only what\u{2019}s important", text: "One sentence per mail, plus the deadline. No newsletters, no ads.")
                WelcomePoint(systemImage: "lock", title: "It all stays on your Mac", text: "Your mail isn\u{2019}t sent anywhere. No account, no tracking.")
                WelcomePoint(systemImage: "eye", title: "Your mail stays as it is", text: "First Bell only reads. It never sends or deletes anything, and never marks mail as read.")
            }
            VStack(alignment: .leading, spacing: 8) {
                RolePicker()
                    .pickerStyle(.segmented)
                    .fixedSize()
                LanguagePicker()
                    .fixedSize()
                Text("Changing the language restarts First Bell.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct WelcomePoint: View {
    let systemImage: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct LanguagePicker: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        Picker("Language", selection: Binding(get: { BellModel.appLanguage }, set: { model.changeLanguage($0) })) {
            Text(verbatim: "English").tag("en")
            Text(verbatim: "T\u{00FC}rk\u{00E7}e").tag("tr")
        }
        .disabled(model.isDemo)
    }
}

private struct MailPage: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Your mail")
            if model.isRefreshing, !model.setupFacts.isMailRead {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Checking your mail\u{2026}")
                }
                Text("Mails read so far: \(model.readCount)")
                    .foregroundStyle(.secondary)
            } else if model.phase == .ready {
                MailProof()
            } else {
                PhaseNotice(phase: model.phase == .starting ? .notAsked : model.phase)
            }
        }
    }
}

private struct MailProof: View {
    @Environment(BellModel.self) private var model

    private var domainHint: LocalizedStringResource {
        model.suggestedSchoolDomains.isEmpty
            ? "The domain is the part after the @ in a school address. Mail from people there counts as important. If teachers and students have different ones, choose who uses which."
            : "If you say yes, mail from people at your school counts as important. If teachers and students have different address endings, choose who uses which."
    }

    var body: some View {
        Label {
            Text("Connected. Recent mails read: \(model.readCount)")
                .font(.headline)
                .accessibilityIdentifier("mail-connected")
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        }
        if !model.failedAccounts.isEmpty {
            NoticeLine(systemImage: "clock.arrow.circlepath", text: "Couldn\u{2019}t read everything in \(model.failedAccounts.formatted(.list(type: .and))). First Bell will try again at the next refresh.")
        }
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: "Accounts")
            ForEach(model.includedAccounts) { Text($0.name) }
        }
        if !model.suggestedSchoolDomains.isEmpty || !model.preferences.schoolDomains.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "Your school\u{2019}s domains")
                ForEach(model.preferences.schoolDomains, id: \.self) { SchoolDomainLine(domain: $0) }
                ForEach(model.suggestedSchoolDomains, id: \.self) { DomainSuggestion(domain: $0) }
                RoleSuggestion()
                Text(domainHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct FirstBriefPage: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Your first brief")
            if let brief = model.briefs.first(where: { $0.kind != .weeklyRecap }) {
                if brief.content.isEmpty {
                    Text("No important mail in the last two days. Your next brief will come on its own.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    BriefBody(brief: brief)
                }
            } else if model.isBuildingFirstBrief || model.isRefreshing {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Preparing your brief\u{2026}")
                }
            } else {
                Text("Connect your mail first, and your brief will show up here.")
                    .foregroundStyle(.secondary)
                Button("Connect your mail") { model.goTo(.mail) }
            }
        }
        .task(id: model.isRefreshing) {
            if !model.isRefreshing { await model.buildFirstBrief() }
        }
    }
}

private struct ExtrasPage: View {
    @Environment(BellModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageTitle(title: "Almost done")
            ExtraRow(systemImage: "bell.badge", title: "Notifications", text: "Get a short message when a brief is ready or something is due soon. It doesn\u{2019}t show what\u{2019}s in your mail unless you turn that on in Settings.") {
                switch model.notificationPermission {
                case .allowed: OnMark()
                case .denied: Button("Open System Settings") { model.openNotificationSettings() }
                case .notAsked, .unknown: Button("Turn on") { model.askForNotifications() }.disabled(model.isDemo)
                }
            }
            ExtraRow(systemImage: "power", title: "Open at login", text: "First Bell can only prepare your briefs while it\u{2019}s open.") {
                if model.loginItem.status == .enabled {
                    OnMark()
                } else if model.loginItem.needsApproval {
                    Button("Open System Settings") { model.loginItem.openSettings() }
                } else {
                    Button("Turn on") { model.loginItem.set(true) }.disabled(model.isDemo)
                }
            }
            if model.loginItem.hasFailed {
                Text("That didn\u{2019}t work. Try again.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            Label {
                Text("You\u{2019}ll find First Bell in the menu bar at the top of your screen. Just click the bell.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "bell")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.loginItem.check()
            Task { await model.checkNotifications() }
        }
    }
}

private struct OnMark: View {
    var body: some View {
        Label("On", systemImage: "checkmark.circle.fill")
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.green)
    }
}

private struct ExtraRow<Control: View>: View {
    let systemImage: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            control
        }
    }
}

private struct SetupButtons: View {
    let step: SetupStep
    @Environment(BellModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        HStack {
            if let previous = step.previous {
                Button("Back") { model.goTo(previous) }
                    .accessibilityIdentifier("setup-back")
            }
            Spacer()
            if let next = step.next {
                Button { model.goTo(next) } label: { Text(nextTitle) }
                    .accessibilityIdentifier("setup-next")
                    .keyboardShortcut(isReady ? .defaultAction : nil)
            } else {
                Button("Done") {
                    model.finishSetup()
                    model.show(.today)
                    dismissWindow(id: WindowName.setup)
                }
                .accessibilityIdentifier("setup-finish")
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }

    private var isReady: Bool { step == .welcome || model.setupFacts.isDone(step) }

    private var nextTitle: LocalizedStringResource {
        if step == .welcome { return "Get started" }
        return isReady ? "Continue" : "Skip for now"
    }
}
