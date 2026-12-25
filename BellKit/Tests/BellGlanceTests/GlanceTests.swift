import Foundation
import Testing
@testable import BellGlance

struct GlanceTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func passedDeadlinesDisappearWithoutTheApp() {
        let glance = Glance(dues: [
            Glance.Due(year: 2026, month: 12, day: 22), Glance.Due(year: 2026, month: 12, day: 21, hour: 9, minute: 30), Glance.Due(year: 2026, month: 12, day: 21)
        ])
        #expect(glance.openDues(at: date(21, 9), calendar: calendar).map(\.day) == [21, 21, 22])
        #expect(glance.openDues(at: date(21, 9, 30), calendar: calendar).map(\.hasTime) == [false, false])
        #expect(glance.openDues(at: date(22), calendar: calendar).map(\.day) == [22])
        #expect(glance.openDues(at: date(23), calendar: calendar).isEmpty)
    }

    @Test func importantMailCountsOnlyToday() {
        let glance = Glance(importantMail: [date(20, 23), date(21, 8), date(21, 10)])
        #expect(glance.importantCount(at: date(21, 12), calendar: calendar) == 2)
        #expect(glance.importantCount(at: date(22), calendar: calendar) == 0)
    }

    @Test func changesCoverMidnightDeadlinesAndAge() {
        let glance = Glance(dues: [Glance.Due(year: 2026, month: 12, day: 21, hour: 14)], updatedAt: date(21, 10))
        #expect(glance.changes(after: date(21, 12), calendar: calendar) == [date(21, 14), date(22), date(22, 10).addingTimeInterval(1), date(23), date(24)])
        #expect(!glance.isStale(at: date(22, 10)) && glance.isStale(at: date(22, 11)))
        #expect(Glance().isStale(at: date(21)))
    }

    @Test func fileIsPrivateAndCanBeRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GlanceFile(folder: folder)
        #expect(file.read() == nil)
        let glance = Glance(dues: [Glance.Due(year: 2026, month: 12, day: 21, title: "Lab report")], importantMail: [date(21)], updatedAt: date(21), language: "tr")
        try file.write(glance)
        #expect(file.read() == glance)
        let path = folder.appending(path: "glance.json").path
        #expect(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int == 0o600)
        #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o700)
        try Data("broken".utf8).write(to: URL(filePath: path))
        #expect(file.read() == nil)
        try file.remove()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        try file.remove()
    }

    @Test func onlyKnownLinksOpen() throws {
        for link in WidgetLink.allCases { #expect(WidgetLink(try #require(link.url)) == link) }
        for text in ["firstbell://delete", "firstbell:", "https://deadlines", "file:///deadlines"] {
            #expect(WidgetLink(try #require(URL(string: text))) == nil)
        }
    }
}
