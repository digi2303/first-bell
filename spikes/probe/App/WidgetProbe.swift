import Foundation
import WidgetKit

enum WidgetProbe {
    static func run() -> [String: Any] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let stamp = ISO8601DateFormatter().string(from: Date())
        let targets = [
            "container": home.appendingPathComponent("Library/Containers/com.digi.firstbell.probe.widget/Data/Documents/probe.txt"),
            "support": home.appendingPathComponent("Library/Application Support/BellProbe/probe.txt")
        ]
        var report: [String: Any] = ["stamp": stamp]
        for (name, url) in targets {
            let start = ContinuousClock.now
            do {
                if name == "support" {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                }
                try Data(stamp.utf8).write(to: url, options: .atomic)
                report[name] = "written in \(elapsed(start)) s"
            } catch {
                report[name] = "failed in \(elapsed(start)) s: \(error)"
            }
        }
        if CommandLine.arguments.contains("control") {
            let start = ContinuousClock.now
            let other = home.appendingPathComponent("Library/Containers/com.apple.TextEdit/Data").path
            do {
                _ = try FileManager.default.contentsOfDirectory(atPath: other)
                report["otherAppContainer"] = "opened in \(elapsed(start)) s"
            } catch {
                report["otherAppContainer"] = "refused in \(elapsed(start)) s, code \((error as NSError).code)"
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        Thread.sleep(forTimeInterval: 2)
        return report
    }
}
