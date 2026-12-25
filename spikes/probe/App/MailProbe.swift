import AppKit
import Foundation

enum MailProbe {
    static func run() async -> [String: Any] {
        var report: [String: Any] = [:]
        let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
        report["mailWasRunning"] = wasRunning
        let frontBefore = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        if !wasRunning, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
            let start = ContinuousClock.now
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.hides = true
            configuration.addsToRecentItems = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            report["launchSeconds"] = elapsed(start)
        }

        let permissionStart = ContinuousClock.now
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.mail")
        let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true)
        report["permissionStatus"] = Int(status)
        report["permissionSeconds"] = elapsed(permissionStart)
        guard status == noErr else { return report }

        if CommandLine.arguments.contains("script") {
            report["osascript"] = osascript()
            return report
        }

        report["runsOnMainThread"] = pthread_main_np() != 0
        let inbox = MailObject.root.property("inmb")
        report["accounts"] = timed { try MailEvents.count("mact", of: .root) }
        report["inboxMailboxes"] = timed { try MailEvents.count("mbxp", of: inbox) }
        report["unifiedInboxSize"] = timed { try MailEvents.count("mssg", of: inbox) }
        report["focusStolen"] = frontBefore != NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        let boxes = (try? MailEvents.count("mbxp", of: inbox)) ?? 0
        report["perAccount"] = stride(from: 1, through: boxes, by: 1).map { index -> [String: Any] in
            let box = inbox.element("mbxp", index: index)
            var result: [String: Any] = ["size": timed { try MailEvents.count("mssg", of: box) }]
            let newest = metadata(of: box)
            if CommandLine.arguments.contains("lookup") {
                result["accountIDFound"] = (try? MailEvents.get(box.property("mact").property("ID  ")).stringValue?.isEmpty == false) ?? false
                result["addressCount"] = (try? MailEvents.get(box.property("mact").property("emad")).numberOfItems) ?? -1
                result["lookup"] = [1, 10, 20].compactMap { position -> String? in
                    guard newest.identifiers.count >= position else { return nil }
                    let identifier = newest.identifiers[position - 1]
                    let start = ContinuousClock.now
                    let found = try? MailEvents.get(box.element("mssg", identifier: identifier).property("ID  ")).int32Value
                    return "\(found == identifier) in \(elapsed(start)) s"
                }
                let start = ContinuousClock.now
                let last = min(200, (try? MailEvents.count("mssg", of: box)) ?? 1)
                let many = try? MailEvents.get(box.elements("mssg", from: 1, through: max(1, last)).property("ID  ")).numberOfItems
                result["manyIDs"] = "\(many ?? -1) in \(elapsed(start)) s"
                return result
            }
            result.merge(newest.report) { first, _ in first }
            result.merge(bodies(of: box, newest: newest)) { first, _ in first }
            return result
        }

        return report
    }

    private struct Newest {
        var report: [String: Any] = [:]
        var identifiers: [Int32] = []
        var read: [Bool] = []
    }

    private static func metadata(of box: MailObject) -> Newest {
        var newest = Newest()
        guard let total = try? MailEvents.count("mssg", of: box), total > 0 else { return newest }
        let messages = box.elements("mssg", from: 1, through: min(20, total))
        let start = ContinuousClock.now
        do {
            newest.identifiers = items(try MailEvents.get(messages.property("ID  "))).map(\.int32Value)
            newest.read = items(try MailEvents.get(messages.property("isrd"))).map(\.booleanValue)
            let dates = items(try MailEvents.get(messages.property("rdrc"))).compactMap(\.dateValue)
            let messageIDs = items(try MailEvents.get(messages.property("meid"))).compactMap(\.stringValue)
            let senders = items(try MailEvents.get(messages.property("sndr"))).compactMap(\.stringValue)
            let subjects = items(try MailEvents.get(messages.property("subj"))).compactMap(\.stringValue)
            newest.report["counts"] = [newest.identifiers.count, newest.read.count, dates.count, messageIDs.count, senders.count, subjects.count]
            newest.report["uniqueMessageIDs"] = Set(messageIDs).count
            newest.report["sortedNewestFirst"] = zip(dates, dates.dropFirst()).allSatisfy { $0 >= $1 }
            newest.report["firstIsNewerThanLast"] = (dates.first ?? .distantPast) > (dates.last ?? .distantPast)
            newest.report["newestAgeHours"] = dates.max().map { (Date().timeIntervalSince($0) / 3600).rounded() } ?? -1
            newest.report["unread"] = newest.read.filter { !$0 }.count
        } catch {
            newest.report["metadataError"] = (error as? MailEventError)?.code ?? 0
        }
        newest.report["metadataSeconds"] = elapsed(start)
        return newest
    }

    private static func bodies(of box: MailObject, newest: Newest) -> [String: Any] {
        guard !newest.identifiers.isEmpty else { return [:] }
        let property = CommandLine.arguments.contains("source") ? "raso" : CommandLine.arguments.contains("headers") ? "alhe" : "ctnt"
        var times: [Double] = []
        var lengths: [Int] = []
        var errors: [Int] = []
        for index in newest.identifiers.indices where times.reduce(0, +) < 25 {
            let message = box.element("mssg", index: index + 1)
            let start = ContinuousClock.now
            do {
                lengths.append(try MailEvents.get(message.property(property), asText: property == "ctnt", timeout: 10).stringValue?.count ?? 0)
            } catch {
                errors.append((error as? MailEventError)?.code ?? 0)
            }
            times.append(elapsed(start))
        }
        Thread.sleep(forTimeInterval: 4)
        let after = metadata(of: box)
        let states = Dictionary(zip(after.identifiers, after.read), uniquingKeysWith: { first, _ in first })
        let touched = zip(newest.identifiers, newest.read).prefix(times.count).filter { states[$0.0] != nil }
        return [
            "bodySeconds": times.map { String(format: "%.2f", $0) }.joined(separator: " "),
            "bodiesRead": lengths.count,
            "emptyBodies": lengths.filter { $0 < 3 }.count,
            "bodyErrors": errors,
            "readStatusCompared": touched.count,
            "unreadCompared": touched.filter { !$0.1 }.count,
            "readStatusChanged": touched.filter { states[$0.0] != $0.1 }.count
        ]
    }

    private static func osascript() -> [String: Any] {
        let source = """
        with timeout of 20 seconds
        tell application id "com.apple.mail"
        set theMessages to messages 1 thru 20 of inbox
        set collected to {}
        repeat with theMessage in theMessages
        set end of collected to {id of theMessage, message id of theMessage, sender of theMessage, subject of theMessage, date received of theMessage, read status of theMessage}
        end repeat
        return count of collected
        end tell
        end timeout
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        let start = ContinuousClock.now
        do { try process.run() } catch { return ["error": "could not start"] }
        process.waitUntilExit()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return ["seconds": elapsed(start), "exit": Int(process.terminationStatus), "messages": text.trimmingCharacters(in: .whitespacesAndNewlines)]
    }

    private static func timed(_ action: () throws -> Int) -> String {
        let start = ContinuousClock.now
        do {
            return "\(try action()) in \(elapsed(start)) s"
        } catch {
            return "error \((error as? MailEventError)?.code ?? 0) after \(elapsed(start)) s"
        }
    }

    private static func items(_ list: NSAppleEventDescriptor) -> [NSAppleEventDescriptor] {
        stride(from: 1, through: list.numberOfItems, by: 1).compactMap { list.atIndex($0) }
    }
}
