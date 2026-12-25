import Foundation

public struct Glance: Codable, Equatable, Sendable {
    public struct Due: Codable, Equatable, Hashable, Sendable {
        public var year: Int
        public var month: Int
        public var day: Int
        public var hour: Int?
        public var minute: Int?
        public var title: String?

        public init(year: Int, month: Int, day: Int, hour: Int? = nil, minute: Int? = nil, title: String? = nil) {
            self.year = year
            self.month = month
            self.day = day
            self.hour = hour
            self.minute = minute
            self.title = title
        }

        public var hasTime: Bool { hour != nil }

        public func start(in calendar: Calendar) -> Date {
            let day = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
            guard let hour else { return day }
            return calendar.date(bySettingHour: hour, minute: minute ?? 0, second: 0, of: day) ?? day
        }

        public func end(in calendar: Calendar) -> Date {
            guard !hasTime else { return start(in: calendar) }
            return calendar.date(byAdding: .day, value: 1, to: start(in: calendar)) ?? .distantPast
        }
    }

    public var dues: [Due]
    public var importantMail: [Date]
    public var updatedAt: Date?
    public var language: String

    public static let dueLimit = 12
    public static let mailLimit = 99
    public static let staleAfter: TimeInterval = 24 * 3600
    static let days = 3

    public init(dues: [Due] = [], importantMail: [Date] = [], updatedAt: Date? = nil, language: String = "en") {
        self.dues = Array(dues.prefix(Self.dueLimit))
        self.importantMail = Array(importantMail.sorted(by: >).prefix(Self.mailLimit))
        self.updatedAt = updatedAt
        self.language = language
    }

    public func openDues(at date: Date, calendar: Calendar) -> [Due] {
        dues.filter { $0.end(in: calendar) > date }.sorted { $0.start(in: calendar) < $1.start(in: calendar) }
    }

    public func importantCount(at date: Date, calendar: Calendar) -> Int {
        importantMail.filter { $0 <= date && calendar.isDate($0, inSameDayAs: date) }.count
    }

    public func isStale(at date: Date) -> Bool {
        guard let updatedAt else { return true }
        return date.timeIntervalSince(updatedAt) > Self.staleAfter
    }

    public func changes(after date: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: date)
        let midnights = (1...Self.days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let ends = dues.map { $0.end(in: calendar) }
        let stale = updatedAt.map { [$0.addingTimeInterval(Self.staleAfter + 1)] } ?? []
        let limit = midnights.last ?? date
        return Set(midnights + ends + stale).filter { $0 > date && $0 <= limit }.sorted()
    }
}

public struct GlanceFile: Sendable {
    public static let folderName = "Widget"
    private let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    private var url: URL { folder.appending(path: "glance.json") }

    public func read() -> Glance? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Glance.self, from: data)
    }

    public func write(_ glance: Glance) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(glance).write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func remove() throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }
}

public enum WidgetLink: String, CaseIterable, Sendable {
    case deadlines, setup

    private static let scheme = "firstbell"

    public init?(_ url: URL) {
        guard url.scheme == Self.scheme, let link = url.host().flatMap(WidgetLink.init(rawValue:)) else { return nil }
        self = link
    }

    public var url: URL? { URL(string: "\(Self.scheme)://\(rawValue)") }
}
