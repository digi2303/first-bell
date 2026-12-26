import Foundation
import GRDB
import Testing
@testable import BellCore

struct CoreTests {
    @Test func foldsTurkishLettersOneToOne() {
        let text = FoldedText("İSTANBUL ışık ÇĞÖŞÜ I 👩‍👩‍👧 é")
        #expect(text.folded.hasPrefix("istanbul isik cgosu i "))
        #expect(text.folded.utf16.count == text.characters.count)
    }

    @Test func parsesSenders() {
        #expect(MailAddress.parse("\"Aksoy, Selin\" <Selin@Lakeside.example>") == ("Aksoy, Selin", "selin@lakeside.example"))
        #expect(MailAddress.parse("plain@x.example") == ("", "plain@x.example"))
        #expect(MailAddress.domain(of: "a@mail.lakeside.example", isWithin: "lakeside.example"))
        #expect(!MailAddress.domain(of: "a@notlakeside.example", isWithin: "lakeside.example"))
    }

    @Test func keepsTheDatabaseFolderPrivate() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try BellStore(folder: folder)
        try await store.updatePreferences { $0.schoolDomains = ["a.example"] }
        let mode = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
        #expect(mode == 0o700)
        #expect(try BellStore(folder: folder).snapshot().preferences.schoolDomains == ["a.example"])
    }

    @Test func settingsFromVersionOneStay() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try BellStore(folder: folder)
        try await DatabaseQueue(path: folder.appendingPathComponent("FirstBell.sqlite").path).write { db in
            let saved = #"{"schoolDomains":["a.example"],"teacherAddresses":["t@a.example"],"newAssignmentAlerts":false,"usesModel":false}"#
            try db.execute(sql: "INSERT OR REPLACE INTO preference (name, value) VALUES ('mail', ?)", arguments: [saved])
        }
        let preferences = try await store.preferences()
        #expect(preferences.role == .student && preferences.audience(of: "a.example") == .everyone)
        #expect(preferences.schoolDomains == ["a.example"] && preferences.isMarkedTeacher("t@a.example"))
        #expect(!preferences.newAssignmentAlerts && !preferences.usesModel)
    }

    @Test func theOwnAddressSuggestsAMode() {
        let accounts = [MailAccount(id: "1", name: "A", addresses: ["a@lakeside.example"])]
        var preferences = MailPreferences()
        preferences.schoolDomains = ["lakeside.example", "my.lakeside.example"]
        #expect(preferences.suggestedRole(for: accounts) == nil)
        preferences.domainAudiences = ["lakeside.example": .teachers, "my.lakeside.example": .students]
        #expect(preferences.suggestedRole(for: accounts) == .teacher)
        preferences.role = .teacher
        #expect(preferences.suggestedRole(for: accounts) == nil)
        let both = accounts + [MailAccount(id: "2", name: "B", addresses: ["b@my.lakeside.example"])]
        #expect(preferences.suggestedRole(for: both) == nil)
        preferences.removeSchoolDomain("lakeside.example")
        #expect(preferences.domainAudiences == ["my.lakeside.example": .students])
    }

    @Test func keepsTheAccountChoice() async throws {
        let store = try BellStore()
        _ = try await store.mergeAccounts([MailAccount(id: "1", name: "Old", addresses: [])])
        try await store.setAccount("1", included: false)
        let merged = try await store.mergeAccounts([MailAccount(id: "1", name: "New", addresses: ["a@x.example"])])
        #expect(merged.first?.name == "New")
        #expect(merged.first?.isIncluded == false)
    }

    @Test func upgradesADatabaseWithMail() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = try DatabaseQueue(path: folder.appendingPathComponent("FirstBell.sqlite").path)
        try BellStore.migrator.migrate(old, upTo: "mail")
        try await old.write { db in
            for (id, verdict) in [(1, "important"), (2, "skipped")] {
                try db.execute(sql: """
                    INSERT INTO mailItem (id, messageID, accountID, libraryID, threadKey, senderName, senderAddress, senderDomain, subject, receivedAt, kind, verdict, reason, stage, attempts)
                    VALUES (?, ?, 'a', 1, 't', 'Ana', 'ana@x.example', 'x.example', 'Hello', '2026-12-21 09:00:00.000', 'person', ?, 'directPerson', 'ready', 0)
                    """, arguments: [id, "\(id)@x", verdict])
            }
        }
        try old.close()
        let snapshot = try BellStore(folder: folder).snapshot()
        #expect(snapshot.visible.map(\.item.stage) == [.pending])
        #expect(snapshot.skipped.map(\.stage) == [.ready])
        #expect(snapshot.visible.first?.item.eventText == nil)
    }

    @Test func workFinishedInAnOlderVersionStaysDone() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = try DatabaseQueue(path: folder.appendingPathComponent("FirstBell.sqlite").path)
        try BellStore.migrator.migrate(old, upTo: "briefs")
        try await old.write { db in
            for (id, doneAt) in [(1, "2026-12-21 10:00:00.000"), (2, nil)] as [(Int, String?)] {
                try db.execute(sql: """
                    INSERT INTO mailItem (id, messageID, accountID, libraryID, threadKey, senderName, senderAddress, senderDomain, subject, receivedAt, kind, verdict, reason, stage, attempts)
                    VALUES (?, ?, 'a', ?, ?, 'Ana', 'ana@x.example', 'x.example', 'Hello', '2026-12-21 09:00:00.000', 'person', 'important', 'directPerson', 'ready', 0)
                    """, arguments: [id, "\(id)@x", id, "\(id)"])
                try db.execute(sql: "INSERT INTO deadline (mailItemID, threadKey, originalText, doneAt) VALUES (?, ?, 'then', ?)", arguments: [id, "\(id)", doneAt])
            }
        }
        try old.close()
        let visible = try BellStore(folder: folder).snapshot().visible
        #expect(Set(visible.filter(\.isDone).map(\.id)) == [1])
        #expect(visible.count == 2)
    }
}
