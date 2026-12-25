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

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

enum WindowName {
    static let main = "main"
}

private struct MenuBarLabel: View {
    let model: BellModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: model.hasNewBrief ? "bell.badge" : "bell")
            .accessibilityLabel(model.hasNewBrief ? Text("First Bell, new brief") : Text("First Bell"))
            .task { model.connectWindow { openWindow(id: WindowName.main) } }
    }
}
