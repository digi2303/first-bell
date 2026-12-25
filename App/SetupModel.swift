import AppKit
import BellCore

extension BellModel {
    var setupFacts: SetupFacts {
        SetupFacts(
            isMailRead: phase == .ready && lastUpdated != nil, hasBrief: !briefs.isEmpty,
            areNotificationsAllowed: notificationPermission == .allowed, opensAtLogin: loginItem.status == .enabled
        )
    }

    var includedAccounts: [MailAccount] { accounts.filter(\.isIncluded) }

    var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    static var appLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }

    func changeLanguage(_ code: String) {
        guard !isDemo, code != Self.appLanguage else { return }
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error == nil else { return }
            Task { @MainActor in NSApplication.shared.terminate(nil) }
        }
    }

    var checkupContext: CheckupContext {
        CheckupContext(
            phase: phase, accounts: includedAccounts, summaryMode: summaryMode, briefPreferences: briefPreferences,
            notifications: notificationPermission, login: loginItem.status, reminders: keeper.reminderAccess, calendar: keeper.calendarAccess
        )
    }
}
