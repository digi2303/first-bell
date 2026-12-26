import BellGlance
import SwiftUI

@main
struct FirstBellApp: App {
    @NSApplicationDelegateAdaptor private var links: LinkOpener
    @State private var model = BellModel.launch(arguments: ProcessInfo.processInfo.arguments)

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(model)
        } label: {
            MenuBarLabel(model: model, links: links)
        }
        .menuBarExtraStyle(.window)

        Window("First Bell", id: WindowName.main) {
            MainView()
                .environment(model)
        }
        .defaultSize(width: 760, height: 560)

        Window("Set up First Bell", id: WindowName.setup) {
            SetupView()
                .environment(model)
        }
        .windowResizability(.contentSize)

        Window("First Bell Help", id: WindowName.help) {
            HelpView()
                .environment(model)
        }
        .defaultSize(width: 620, height: 640)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates\u{2026}") { model.updater.check() }
                    .disabled(!model.updater.canCheck)
            }
            CommandGroup(replacing: .help) {
                Button("First Bell Help") { model.openHelp() }
                    .keyboardShortcut("?")
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

@MainActor
final class LinkOpener: NSObject, NSApplicationDelegate {
    private var waiting: WidgetLink?

    var onOpen: ((WidgetLink) -> Void)? {
        didSet {
            guard let waiting, let onOpen else { return }
            self.waiting = nil
            onOpen(waiting)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let link = urls.lazy.compactMap(WidgetLink.init).first else { return }
        guard let onOpen else {
            waiting = link
            return
        }
        onOpen(link)
    }
}

enum WindowName {
    static let main = "main"
    static let setup = "setup"
    static let help = "help"
}

private struct MenuBarLabel: View {
    let model: BellModel
    let links: LinkOpener
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var swingFrame: Int?

    private var image: NSImage {
        guard let swingFrame else { return model.hasNewBrief ? MenuBarIcon.badged : MenuBarIcon.plain }
        return (model.hasNewBrief ? MenuBarIcon.badgedSwing : MenuBarIcon.plainSwing)[swingFrame]
    }

    var body: some View {
        Image(nsImage: image)
            .accessibilityLabel(model.hasNewBrief ? Text("First Bell, new brief") : Text("First Bell"))
            .task {
                model.connectWindows { openWindow(id: $0) }
                links.onOpen = { model.open($0) }
                if model.showsSettingsInDemo { openSettings() }
            }
            .task(id: model.bellSwings) { await swing() }
    }

    private func swing() async {
        guard model.bellSwings > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        for frame in MenuBarIcon.plainSwing.indices {
            swingFrame = frame
            do { try await Task.sleep(for: MenuBarIcon.frameTime) } catch { return }
        }
        swingFrame = nil
    }
}
