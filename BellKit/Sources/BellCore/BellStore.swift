import Foundation
import GRDB

public struct MailWithDeadline: Identifiable, Hashable, Sendable {
    public var item: MailItem
    public var deadline: Deadline?

    public init(item: MailItem, deadline: Deadline?) {
        self.item = item
        self.deadline = deadline
    }

    public var id: Int64 { item.id ?? 0 }

    public var isDone: Bool { item.doneAt != nil }

    public var withDoneDeadline: MailWithDeadline? {
        guard let doneAt = deadline?.doneAt else { return nil }
        var mail = self
        mail.item.doneAt = doneAt
        return mail
    }
}

public struct MailSnapshot: Equatable, Sendable {
    public var visible: [MailWithDeadline] = []
    public var skipped: [MailItem] = []
    public var accounts: [MailAccount] = []
    public var rules: [MailRule] = []
    public var preferences = MailPreferences()
    public var briefPreferences = BriefPreferences()
    public var briefs: [Brief] = []
    public var setup = SetupProgress()
    public var readCount = 0

    public init() {}
}

public final class BellStore: Sendable {
    private let writer: any DatabaseWriter

    public init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        writer = try DatabasePool(path: folder.appendingPathComponent("FirstBell.sqlite").path)
        try Self.migrator.migrate(writer)
    }

    public init() throws {
        writer = try DatabaseQueue()
        try Self.migrator.migrate(writer)
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("mail") { db in
            try db.create(table: "account") { table in
                table.primaryKey("id", .text)
                table.column("name", .text).notNull()
                table.column("addresses", .jsonText).notNull()
                table.column("isIncluded", .boolean).notNull()
                table.column("lastReadAt", .datetime)
                table.column("lastReadFailed", .boolean).notNull()
            }
            try db.create(table: "mailItem") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("messageID", .text).notNull().unique()
                table.column("accountID", .text).notNull()
                table.column("libraryID", .integer).notNull()
                table.column("threadKey", .text).notNull().indexed()
                table.column("senderName", .text).notNull()
                table.column("senderAddress", .text).notNull()
                table.column("senderDomain", .text).notNull()
                table.column("subject", .text).notNull()
                table.column("receivedAt", .datetime).notNull().indexed()
                table.column("kind", .text).notNull()
                table.column("verdict", .text).notNull()
                table.column("reason", .text).notNull()
                table.column("stage", .text).notNull()
                table.column("attempts", .integer).notNull()
                table.column("sentence", .text)
                table.column("sentenceSource", .text)
            }
            try db.create(table: "deadline") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("mailItemID", .integer).notNull().unique().references("mailItem", onDelete: .cascade)
                table.column("threadKey", .text).notNull().indexed()
                table.column("year", .integer)
                table.column("month", .integer)
                table.column("day", .integer)
                table.column("hour", .integer)
                table.column("minute", .integer)
                table.column("originalText", .text).notNull()
                table.column("previousText", .text)
                table.column("doneAt", .datetime)
            }
            try db.create(table: "mailRule") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("action", .text).notNull()
                table.column("scope", .text).notNull()
                table.column("value", .text).notNull()
                table.column("createdAt", .datetime).notNull()
                table.uniqueKey(["scope", "value"], onConflict: .replace)
            }
            try db.create(table: "seenMessage") { table in
                table.column("accountID", .text).notNull()
                table.column("messageID", .text).notNull()
                table.column("receivedAt", .datetime).notNull()
                table.primaryKey(["accountID", "messageID"], onConflict: .replace)
            }
            try db.create(table: "preference") { table in
                table.primaryKey("name", .text)
                table.column("value", .text).notNull()
            }
        }
        migrator.registerMigration("eventDates") { db in
            try db.alter(table: "mailItem") { table in
                table.add(column: "eventText", .text)
                table.add(column: "eventYear", .integer)
                table.add(column: "eventMonth", .integer)
                table.add(column: "eventDay", .integer)
            }
            try db.execute(sql: "UPDATE mailItem SET stage = 'pending', attempts = 0 WHERE verdict IN ('important', 'maybe')")
        }
        migrator.registerMigration("briefs") { db in
            try db.alter(table: "mailItem") { table in
                table.add(column: "briefedAt", .datetime)
            }
            try db.alter(table: "deadline") { table in
                table.add(column: "notifiedAt", .datetime)
                table.add(column: "reminderID", .text)
                table.add(column: "reminderAddedAt", .datetime)
                table.add(column: "calendarAddedAt", .datetime)
            }
            try db.create(table: "brief") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("kind", .text).notNull()
                table.column("scheduledAt", .datetime).notNull().indexed()
                table.column("createdAt", .datetime).notNull()
                table.column("content", .jsonText).notNull()
                table.column("openedAt", .datetime)
            }
            try db.execute(sql: "UPDATE mailItem SET stage = 'pending', attempts = 0 WHERE instr(senderName, ?) > 0", arguments: ["' via "])
            try db.execute(sql: "UPDATE mailItem SET senderName = substr(senderName, 1, instr(senderName, ?) - 1) WHERE instr(senderName, ?) > 1", arguments: ["' via ", "' via "])
        }
        migrator.registerMigration("doneMail") { db in
            try db.alter(table: "mailItem") { table in
                table.add(column: "doneAt", .datetime)
            }
            try db.execute(sql: "UPDATE mailItem SET doneAt = (SELECT doneAt FROM deadline WHERE deadline.mailItemID = mailItem.id)")
        }
        return migrator
    }

    public func snapshots() -> AsyncThrowingStream<MailSnapshot, any Error> {
        let observation = ValueObservation.tracking { try Self.fetchSnapshot($0) }.removeDuplicates()
        let writer = writer
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await snapshot in observation.values(in: writer) { continuation.yield(snapshot) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func snapshot() throws -> MailSnapshot {
        try writer.read { try Self.fetchSnapshot($0) }
    }

    private static func fetchSnapshot(_ db: Database) throws -> MailSnapshot {
        var snapshot = MailSnapshot()
        let newestFirst = MailItem.order(Column("receivedAt").desc)
        let deadlines = try Deadline.fetchAll(db)
        let openMails = deadlines.filter { $0.doneAt == nil }.map(\.mailItemID)
        let newest = try newestFirst.filter(Column("verdict") != Verdict.skipped).limit(300).fetchAll(db)
        let known = Set(newest.compactMap(\.id))
        let shown = try newest + newestFirst
            .filter(Column("verdict") != Verdict.skipped && openMails.filter { !known.contains($0) }.contains(Column("id")))
            .fetchAll(db)
        let byMail = Dictionary(deadlines.map { ($0.mailItemID, $0) }, uniquingKeysWith: { first, _ in first })
        snapshot.visible = shown.map { MailWithDeadline(item: $0, deadline: $0.id.flatMap { byMail[$0] }) }
        snapshot.skipped = try newestFirst.filter(Column("verdict") == Verdict.skipped).limit(300).fetchAll(db)
        snapshot.accounts = try MailAccount.order(Column("name")).fetchAll(db)
        snapshot.rules = try MailRule.order(Column("createdAt").desc).fetchAll(db)
        snapshot.preferences = try fetchPreferences(db)
        snapshot.briefPreferences = try fetchBriefPreferences(db)
        snapshot.briefs = try Brief.order(Column("scheduledAt").desc, Column("id").desc).fetchAll(db)
        snapshot.setup = try fetchStored("setup", standard: SetupProgress(), db)
        snapshot.readCount = try Int.fetchOne(db, sql: "SELECT COUNT(DISTINCT messageID) FROM seenMessage") ?? 0
        return snapshot
    }

    private static func fetchPreferences(_ db: Database) throws -> MailPreferences {
        try fetchStored("mail", standard: MailPreferences(), db)
    }

    private static func fetchBriefPreferences(_ db: Database) throws -> BriefPreferences {
        try fetchStored("briefs", standard: BriefPreferences(), db)
    }

    private static func fetchStored<Value: Codable>(_ name: String, standard: Value, _ db: Database) throws -> Value {
        guard let text = try String.fetchOne(db, sql: "SELECT value FROM preference WHERE name = ?", arguments: [name]),
              let stored = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
              let base = try JSONSerialization.jsonObject(with: JSONEncoder().encode(standard)) as? [String: Any] else { return standard }
        let merged = try JSONSerialization.data(withJSONObject: base.merging(stored) { _, saved in saved })
        return (try? JSONDecoder().decode(Value.self, from: merged)) ?? standard
    }

    private static func save(_ value: some Encodable, as name: String, _ db: Database) throws {
        let text = String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        try db.execute(sql: "INSERT OR REPLACE INTO preference (name, value) VALUES (?, ?)", arguments: [name, text])
    }

    public func updateBriefPreferences(at now: Date, _ change: @escaping @Sendable (inout BriefPreferences) -> Void) async throws {
        try await writer.write { db in
            let before = try Self.fetchBriefPreferences(db)
            var preferences = before
            change(&preferences)
            if preferences.activeSince == nil || preferences.times != before.times { preferences.activeSince = now }
            if preferences != before { try Self.save(preferences, as: "briefs", db) }
        }
    }

    public func updateSetup(_ change: @escaping @Sendable (inout SetupProgress) -> Void) async throws {
        try await writer.write { db in
            let before = try Self.fetchStored("setup", standard: SetupProgress(), db)
            var progress = before
            change(&progress)
            if progress != before { try Self.save(progress, as: "setup", db) }
        }
    }

    public func isSound() async -> Bool {
        do {
            return try await writer.write { db in
                try Self.save(true, as: "check", db)
                try db.execute(sql: "DELETE FROM preference WHERE name = 'check'")
                return try String.fetchOne(db, sql: "PRAGMA quick_check") == "ok"
            }
        } catch {
            return false
        }
    }

    public func deleteEverything() async throws {
        try await writer.write { db in
            for table in ["deadline", "mailItem", "seenMessage", "brief", "mailRule", "account", "preference"] {
                try db.execute(sql: "DELETE FROM \(table)")
            }
            if try db.tableExists("sqlite_sequence") { try db.execute(sql: "DELETE FROM sqlite_sequence") }
        }
        try await writer.vacuum()
        try await writer.writeWithoutTransaction { db in
            if try String.fetchOne(db, sql: "PRAGMA journal_mode") == "wal" { _ = try db.checkpoint(.truncate) }
        }
    }

    func saveBrief(_ brief: Brief, covering mails: [Int64]) async throws -> Brief {
        try await writer.write { db in
            var brief = brief
            try brief.insert(db)
            try MailItem.filter(mails.contains(Column("id"))).updateAll(db, Column("briefedAt").set(to: brief.createdAt))
            return brief
        }
    }

    public func openBriefs(at date: Date) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE brief SET openedAt = ? WHERE openedAt IS NULL", arguments: [date])
        }
    }

    public func markNotified(_ deadlines: [Int64], at date: Date) async throws {
        try await writer.write { db in
            _ = try Deadline.filter(deadlines.contains(Column("id"))).updateAll(db, Column("notifiedAt").set(to: date))
        }
    }

    public func markInReminders(_ deadlineID: Int64, identifier: String, at date: Date) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE deadline SET reminderID = ?, reminderAddedAt = ? WHERE id = ?", arguments: [identifier, date, deadlineID])
        }
    }

    public func markInCalendar(_ deadlineID: Int64, at date: Date) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE deadline SET calendarAddedAt = ? WHERE id = ?", arguments: [date, deadlineID])
        }
    }

    public func preferences() async throws -> MailPreferences {
        try await writer.read { try Self.fetchPreferences($0) }
    }

    public func updatePreferences(_ change: @escaping @Sendable (inout MailPreferences) -> Void) async throws {
        try await writer.write { db in
            let before = try Self.fetchPreferences(db)
            var preferences = before
            change(&preferences)
            guard preferences != before else { return }
            try Self.save(preferences, as: "mail", db)
            for var item in try MailItem.fetchAll(db) where Self.adjust(&item, from: before, to: preferences) {
                try item.update(db)
            }
        }
    }

    private static func adjust(_ item: inout MailItem, from before: MailPreferences, to after: MailPreferences) -> Bool {
        guard ![.ownChoice, .ownRuleAlways, .ownRuleNever].contains(item.reason) else { return false }
        if item.reason == .schoolAlert, !after.allows(item.kind) {
            apply(.skipped, reason: .alertSwitchedOff, to: &item)
            return true
        }
        if item.reason == .alertSwitchedOff, after.allows(item.kind) {
            apply(.important, reason: .schoolAlert, to: &item)
            return true
        }
        let isTeacher = after.isMarkedTeacher(item.senderAddress)
        if isTeacher != before.isMarkedTeacher(item.senderAddress) {
            if isTeacher, item.kind != .submissionReceipt, item.verdict != .security {
                apply(.important, reason: .markedTeacher, to: &item)
                return true
            }
            if !isTeacher, item.reason == .markedTeacher {
                readAgain(&item)
                return true
            }
        }
        let changedSchool = before.isSchool(item.senderAddress) != after.isSchool(item.senderAddress)
        let changedAudience = [.schoolPerson, .schoolStaff].contains(item.reason)
            && before.audience(of: item.senderDomain) != after.audience(of: item.senderDomain)
        guard changedSchool || changedAudience, item.verdict != .security else { return false }
        readAgain(&item)
        return true
    }

    private static func readAgain(_ item: inout MailItem) {
        item.stage = .pending
        item.attempts = 0
    }

    public func mergeAccounts(_ found: [MailAccount]) async throws -> [MailAccount] {
        try await writer.write { db in
            let known = Dictionary(uniqueKeysWithValues: try MailAccount.fetchAll(db).map { ($0.id, $0) })
            var merged: [MailAccount] = []
            for account in found {
                var updated = known[account.id] ?? account
                updated.name = account.name
                updated.addresses = account.addresses
                try updated.save(db)
                merged.append(updated)
            }
            try MailAccount.filter(!found.map(\.id).contains(Column("id"))).deleteAll(db)
            return merged
        }
    }

    public func setAccount(_ id: String, included: Bool) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE account SET isIncluded = ? WHERE id = ?", arguments: [included, id])
        }
    }

    public func finishReading(account id: String, at date: Date, failed: Bool) async throws {
        try await writer.write { db in
            if failed {
                try db.execute(sql: "UPDATE account SET lastReadFailed = 1 WHERE id = ?", arguments: [id])
            } else {
                try db.execute(sql: "UPDATE account SET lastReadFailed = 0, lastReadAt = ? WHERE id = ?", arguments: [date, id])
            }
        }
    }

    public func seenMessages(account id: String) async throws -> Set<String> {
        try await writer.read { db in
            try String.fetchSet(db, sql: "SELECT messageID FROM seenMessage WHERE accountID = ?", arguments: [id])
        }
    }

    public func saveNew(_ items: [MailItem], account id: String) async throws {
        try await writer.write { db in
            for item in items {
                try db.execute(
                    sql: "INSERT INTO seenMessage (accountID, messageID, receivedAt) VALUES (?, ?, ?)",
                    arguments: [id, item.messageID, item.receivedAt]
                )
                var item = item
                if try MailItem.filter(Column("messageID") == item.messageID).isEmpty(db) {
                    try item.insert(db)
                }
            }
        }
    }

    public func pendingItems(maximumAttempts: Int = 4) async throws -> [MailItem] {
        try await writer.read { db in
            try MailItem
                .filter(Column("stage") == ProcessingStage.pending && Column("attempts") < maximumAttempts)
                .order(Column("receivedAt").desc)
                .fetchAll(db)
        }
    }

    public func countFailedAttempt(_ item: MailItem) async throws {
        try await writer.write { db in
            try db.execute(sql: "UPDATE mailItem SET attempts = attempts + 1 WHERE id = ?", arguments: [item.id])
        }
    }

    public func finish(_ item: MailItem, deadline: (moment: DueMoment?, text: String)?) async throws {
        try await writer.write { db in
            guard let id = item.id, let stored = try MailItem.fetchOne(db, key: id) else { return }
            var item = item
            if stored.reason == .ownChoice || stored.reason == .ownRuleNever || stored.reason == .ownRuleAlways {
                item.verdict = stored.verdict
                item.reason = stored.reason
            }
            item.doneAt = stored.doneAt
            item.briefedAt = stored.briefedAt
            item.stage = .ready
            try item.update(db)
            guard item.verdict != .skipped, let deadline else { return }

            let earlier = try Deadline.fetchOne(db, sql: """
                SELECT deadline.* FROM deadline JOIN mailItem ON mailItem.id = deadline.mailItemID
                WHERE deadline.threadKey = ? AND deadline.mailItemID <> ? AND mailItem.receivedAt <= ?
                ORDER BY mailItem.receivedAt DESC LIMIT 1
                """, arguments: [item.threadKey, id, item.receivedAt])
            let newer = try Bool.fetchOne(db, sql: """
                SELECT EXISTS(SELECT 1 FROM deadline JOIN mailItem ON mailItem.id = deadline.mailItemID
                WHERE deadline.threadKey = ? AND mailItem.receivedAt > ?)
                """, arguments: [item.threadKey, item.receivedAt]) ?? false
            if newer { return }
            var fresh = Deadline(mailItemID: id, threadKey: item.threadKey, moment: deadline.moment, originalText: deadline.text)
            if let earlier {
                if earlier.moment == fresh.moment && (fresh.moment != nil || earlier.originalText == fresh.originalText) {
                    fresh.previousText = earlier.previousText
                    fresh.keepState(of: earlier)
                } else {
                    fresh.previousText = earlier.originalText
                    fresh.reminderID = earlier.reminderID
                }
                try earlier.delete(db)
            }
            if let own = try Deadline.filter(Column("mailItemID") == id).fetchOne(db),
               own.moment == fresh.moment, fresh.moment != nil || own.originalText == fresh.originalText {
                fresh.keepState(of: own)
                fresh.previousText = fresh.previousText ?? own.previousText
            }
            try Deadline.filter(Column("mailItemID") == id).deleteAll(db)
            try fresh.insert(db)
            if fresh.doneAt == nil, item.doneAt != nil {
                item.doneAt = nil
                try item.update(db)
            }
        }
    }

    public func setDone(_ mails: [Int64], at date: Date?) async throws {
        try await writer.write { db in
            _ = try MailItem.filter(mails.contains(Column("id"))).updateAll(db, Column("doneAt").set(to: date))
            _ = try Deadline.filter(mails.contains(Column("mailItemID"))).updateAll(db, Column("doneAt").set(to: date))
        }
    }

    public func addDeadline(_ title: String, due moment: DueMoment, at now: Date) async throws {
        try await writer.write { db in
            var item = MailItem(ownDeadline: title, at: now)
            try item.insert(db)
            guard let id = item.id else { return }
            var deadline = Deadline(mailItemID: id, threadKey: item.threadKey, moment: moment, originalText: "")
            try deadline.insert(db)
        }
    }

    public func changeDeadline(_ itemID: Int64, title: String, due moment: DueMoment, at now: Date) async throws {
        try await writer.write { db in
            guard var item = try MailItem.fetchOne(db, key: itemID), item.isOwnDeadline,
                  var deadline = try Deadline.filter(Column("mailItemID") == itemID).fetchOne(db) else { return }
            item.subject = title
            if deadline.moment != moment {
                deadline.move(to: moment)
                item.receivedAt = now
                try deadline.update(db)
            }
            try item.update(db)
        }
    }

    public func deleteDeadline(_ itemID: Int64) async throws {
        try await writer.write { db in
            _ = try MailItem.filter(Column("id") == itemID && Column("kind") == MailKind.ownDeadline).deleteAll(db)
        }
    }

    public func choose(_ verdict: Verdict, for itemID: Int64) async throws {
        try await writer.write { db in
            guard var item = try MailItem.fetchOne(db, key: itemID) else { return }
            Self.apply(verdict, reason: .ownChoice, to: &item)
            item.doneAt = nil
            try item.update(db)
        }
    }

    public func addRule(_ rule: MailRule) async throws {
        try await writer.write { db in
            var rule = rule
            try rule.insert(db)
            for var item in try MailItem.fetchAll(db) where rule.matches(address: item.senderAddress, kind: item.kind) {
                Self.apply(rule.action == .always ? .important : .skipped, reason: rule.action == .always ? .ownRuleAlways : .ownRuleNever, to: &item)
                try item.update(db)
            }
        }
    }

    public func deleteRule(_ id: Int64) async throws {
        try await writer.write { db in
            guard let rule = try MailRule.fetchOne(db, key: id) else { return }
            try rule.delete(db)
            for var item in try MailItem.fetchAll(db) where rule.matches(address: item.senderAddress, kind: item.kind) {
                guard item.reason == .ownRuleAlways || item.reason == .ownRuleNever else { continue }
                item.reason = .unclear
                Self.readAgain(&item)
                try item.update(db)
            }
        }
    }

    public func rules() async throws -> [MailRule] {
        try await writer.read { try MailRule.order(Column("createdAt").desc).fetchAll($0) }
    }

    public func prune(olderThan date: Date) async throws {
        try await writer.write { db in
            try db.execute(sql: "DELETE FROM mailItem WHERE receivedAt < ? AND kind <> ?", arguments: [date, MailKind.ownDeadline])
            for item in try MailItem.filter(Column("kind") == MailKind.ownDeadline).fetchAll(db) {
                let deadline = try Deadline.filter(Column("mailItemID") == item.id).fetchOne(db)
                if (deadline?.moment?.latest(in: .current) ?? item.receivedAt) < date { try item.delete(db) }
            }
            try db.execute(sql: "DELETE FROM seenMessage WHERE receivedAt < ?", arguments: [date])
            try db.execute(sql: "DELETE FROM brief WHERE scheduledAt < ?", arguments: [date])
        }
    }

    private static func apply(_ verdict: Verdict, reason: VerdictReason, to item: inout MailItem) {
        item.verdict = verdict
        item.reason = reason
        if verdict != .skipped && item.sentence == nil {
            item.stage = .pending
            item.attempts = 0
        }
    }
}
