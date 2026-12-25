import OSLog
import SwiftUI
import WidgetKit

struct ProbeEntry: TimelineEntry {
    let date: Date
    let container: String
    let support: String
}

struct ProbeTimeline: TimelineProvider {
    func placeholder(in context: Context) -> ProbeEntry {
        ProbeEntry(date: .now, container: "placeholder", support: "placeholder")
    }

    func getSnapshot(in context: Context, completion: @escaping (ProbeEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProbeEntry>) -> Void) {
        completion(Timeline(entries: [load()], policy: .after(.now.addingTimeInterval(900))))
    }

    private func load() -> ProbeEntry {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let record = getpwuid(getuid())
        let home = URL(fileURLWithPath: record.map { String(cString: $0.pointee.pw_dir) } ?? "/")
        let entry = ProbeEntry(
            date: .now,
            container: read(documents.appendingPathComponent("probe.txt")),
            support: read(home.appendingPathComponent("Library/Application Support/BellProbe/probe.txt"))
        )
        let container = entry.container
        let support = entry.support
        Logger(subsystem: "com.digi.firstbell.probe", category: "widget")
            .notice("container=\(container, privacy: .public) support=\(support, privacy: .public)")
        return entry
    }

    private func read(_ url: URL) -> String {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch {
            return "failed \((error as NSError).code)"
        }
    }
}

struct ProbeView: View {
    let entry: ProbeEntry

    var body: some View {
        VStack(alignment: .leading) {
            Text(entry.container)
            Text(entry.support)
        }
        .font(.caption)
        .containerBackground(.background, for: .widget)
    }
}

@main
struct ProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "probe", provider: ProbeTimeline()) { ProbeView(entry: $0) }
            .configurationDisplayName("Bell Probe")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
