import Foundation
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

    @Test func keepsTheAccountChoice() async throws {
        let store = try BellStore()
        _ = try await store.mergeAccounts([MailAccount(id: "1", name: "Old", addresses: [])])
        try await store.setAccount("1", included: false)
        let merged = try await store.mergeAccounts([MailAccount(id: "1", name: "New", addresses: ["a@x.example"])])
        #expect(merged.first?.name == "New")
        #expect(merged.first?.isIncluded == false)
    }
}
