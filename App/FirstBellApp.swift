import SwiftUI

@main
struct FirstBellApp: App {
    @State private var model = BellModel.launch(arguments: ProcessInfo.processInfo.arguments)

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(model)
        } label: {
            MenuBarLabel(model: model)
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

enum WindowName {
    static let main = "main"
    static let setup = "setup"
    static let help = "help"
}

private struct MenuBarLabel: View {
    let model: BellModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(systemName: model.hasNewBrief ? "bell.badge" : "bell")
            .accessibilityLabel(model.hasNewBrief ? Text("First Bell, new brief") : Text("First Bell"))
            .task {
                model.connectWindows { openWindow(id: $0) }
                if model.showsSettingsInDemo { openSettings() }
            }
    }
}
