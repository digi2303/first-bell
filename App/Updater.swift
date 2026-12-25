import Combine
import Foundation
import Observation
import Sparkle

@MainActor
@Observable
final class Updater: NSObject, @MainActor SPUStandardUserDriverDelegate {
    private(set) var availableVersion: String?
    private(set) var canCheck = false
    private(set) var checksAutomatically = true

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var watchers: Set<AnyCancellable> = []

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func start() {
        guard controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in self?.canCheck = $0 }.store(in: &watchers)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates).sink { [weak self] in self?.checksAutomatically = $0 }.store(in: &watchers)
    }

    func check() {
        controller?.checkForUpdates(nil)
    }

    func setChecksAutomatically(_ isOn: Bool) {
        controller?.updater.automaticallyChecksForUpdates = isOn
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { availableVersion = update.displayVersionString }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        availableVersion = nil
    }
}

enum WebAddress {
    static let website = address("FirstBellWebsite")
    static let source = address("FirstBellSource")

    private static func address(_ key: String) -> URL? {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap(URL.init(string:))
    }
}
