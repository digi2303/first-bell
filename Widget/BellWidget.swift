import BellGlance
import SwiftUI
import WidgetKit

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance?
}

struct GlanceProvider: TimelineProvider {
    private var file: GlanceFile {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir }.map { String(cString: $0) } ?? NSHomeDirectory()
        return GlanceFile(folder: URL(filePath: home).appending(path: "Library/Application Support/First Bell").appending(path: GlanceFile.folderName))
    }

    func placeholder(in context: Context) -> GlanceEntry {
        GlanceEntry(date: .now, glance: .example(at: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(GlanceEntry(date: .now, glance: context.isPreview ? .example(at: .now) : file.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let now = Date.now
        let glance = file.read()
        let changes = glance?.changes(after: now, calendar: .autoupdatingCurrent) ?? []
        let entries = ([now] + changes).map { GlanceEntry(date: $0, glance: glance) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

extension Glance {
    static func example(at date: Date) -> Glance {
        let calendar = Calendar.autoupdatingCurrent
        let dues = [(1, 23, 59), (3, 9, 0), (5, 17, 0)].compactMap { days, hour, minute -> Due? in
            guard let day = calendar.date(byAdding: .day, value: days, to: date) else { return nil }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            return Due(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0, hour: hour, minute: minute)
        }
        return Glance(dues: dues, importantMail: [date, date], updatedAt: date, language: Bundle.main.preferredLocalizations.first ?? "en")
    }
}

@main
struct BellWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.digi.firstbell.glance", provider: GlanceProvider()) { entry in
            GlanceView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Next deadline")
        .description("Your next deadline and today\u{2019}s important mail.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
