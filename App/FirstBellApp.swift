import SwiftUI

@main
struct FirstBellApp: App {
    @State private var model = BellModel.launch(arguments: ProcessInfo.processInfo.arguments)

    var body: some Scene {
        MenuBarExtra("First Bell", systemImage: "bell") {
            PopoverView()
                .environment(model)
        }
        .menuBarExtraStyle(.window)

        Window("Skipped mail", id: WindowName.skipped) {
            SkippedView()
                .environment(model)
        }
        .defaultSize(width: 560, height: 520)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

enum WindowName {
    static let skipped = "skipped"
}
