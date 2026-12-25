import Foundation

enum CloudProbe {
    static func run() -> [String: Any] {
        let manager = FileManager.default
        let documents = manager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/iCloud~is~workflow~my~workflows/Documents")
        let folder = documents.appendingPathComponent("FirstBellProbe")
        let file = folder.appendingPathComponent("brief.txt")
        var steps: [[String: Any]] = []

        func step(_ name: String, _ action: () throws -> String) {
            let start = ContinuousClock.now
            do {
                let detail = try action()
                steps.append(["step": name, "ok": true, "detail": detail, "seconds": elapsed(start)])
            } catch {
                steps.append(["step": name, "ok": false, "detail": String(describing: error), "seconds": elapsed(start)])
            }
        }

        step("list") { String(try manager.contentsOfDirectory(atPath: documents.path).count) }
        step("create folder") {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            return ""
        }
        step("coordinated write") {
            var coordinationError: NSError?
            var writeError: Error?
            NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordinationError) { url in
                do { try Data("probe\n".utf8).write(to: url, options: .atomic) } catch { writeError = error }
            }
            if let error = coordinationError ?? writeError { throw error }
            return ""
        }
        step("read") { try String(contentsOf: file, encoding: .utf8) }
        step("resource values") {
            let values = try file.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsUploadedKey])
            return "ubiquitous=\(String(describing: values.isUbiquitousItem)) status=\(String(describing: values.ubiquitousItemDownloadingStatus?.rawValue)) uploaded=\(String(describing: values.ubiquitousItemIsUploaded))"
        }
        return ["steps": steps]
    }
}
