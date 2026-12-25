import BellGlance
import SwiftUI
import WidgetKit

struct GlanceView: View {
    let entry: GlanceEntry
    @Environment(\.widgetFamily) private var family

    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        Group {
            if let glance = entry.glance {
                let texts = GlanceTexts(language: glance.language, date: entry.date, calendar: calendar)
                let dues = glance.openDues(at: entry.date, calendar: calendar)
                if family == .systemMedium, dues.count > 1 {
                    HStack(alignment: .top, spacing: 16) {
                        NextDue(glance: glance, due: dues.first, texts: texts)
                        Divider()
                        LaterDues(dues: Array(dues.dropFirst().prefix(glance.dues.contains { $0.title != nil } ? 2 : 3)), texts: texts)
                    }
                } else {
                    NextDue(glance: glance, due: dues.first, texts: texts)
                }
            } else {
                NotConnected(texts: GlanceTexts(language: nil, date: entry.date, calendar: calendar))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL((entry.glance == nil ? WidgetLink.setup : .deadlines).url)
    }
}

private struct NextDue: View {
    let glance: Glance
    let due: Glance.Due?
    let texts: GlanceTexts

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label { Text(texts("Next deadline")) } icon: { Image(systemName: "bell.fill").foregroundStyle(.tint) }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.bottom, 4)
            if let due {
                Text(texts.day(of: due))
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let time = texts.time(of: due) {
                    Text(time)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                if let title = due.title {
                    Text(title)
                        .font(.callout)
                        .lineLimit(2)
                        .privacySensitive()
                }
            } else {
                Text(texts("No open deadlines"))
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Text(footer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var footer: String {
        if glance.isStale(at: entryDate) { return texts("Open First Bell to update") }
        return texts("Important mail today: \(glance.importantCount(at: entryDate, calendar: texts.calendar))")
    }

    private var entryDate: Date { texts.date }
}

private struct LaterDues: View {
    let dues: [Glance.Due]
    let texts: GlanceTexts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(texts("After that"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(dues.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 1) {
                    Text([texts.day(of: dues[index]), texts.time(of: dues[index])].compactMap(\.self).joined(separator: " "))
                        .font(.callout.weight(.medium))
                        .minimumScaleFactor(0.8)
                    if let title = dues[index].title {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .privacySensitive()
                    }
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NotConnected: View {
    let texts: GlanceTexts

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "bell")
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(texts("Open First Bell to get started"))
                .font(.headline)
                .lineLimit(3)
        }
    }
}

struct GlanceTexts {
    let date: Date
    let calendar: Calendar
    private let locale: Locale

    init(language: String?, date: Date, calendar: Calendar) {
        self.date = date
        self.calendar = calendar
        var parts = Locale.Components(locale: .autoupdatingCurrent)
        parts.languageComponents = Locale.Language.Components(identifier: language ?? Bundle.main.preferredLocalizations.first ?? "en")
        locale = Locale(components: parts)
    }

    func callAsFunction(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    func day(of due: Glance.Due) -> String {
        let start = due.start(in: calendar)
        if calendar.isDate(start, inSameDayAs: date) { return self("Today") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: date), calendar.isDate(start, inSameDayAs: tomorrow) { return self("Tomorrow") }
        return start.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).day().month(.abbreviated))
    }

    func time(of due: Glance.Due) -> String? {
        guard due.hasTime else { return nil }
        return due.start(in: calendar).formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
    }
}
