import AppKit
import Foundation
import SwiftData
import TidalCore

/// Adds tasks that other tools drop into `~/Library/Application Support/Tidal/Import/`.
///
/// Each `.json` file holds an `ImportBatch`. Every task's text goes through the normal
/// quick-add parser and `TaskFactory`, so dates, `#project`, `/section` and `p1`–`p4`
/// behave exactly as when typed. Tasks without a `#project` land in the Inbox.
///
/// Senders should write to a temporary name (anything not ending in `.json`) and then
/// rename, so Tidal never reads a half-written file. Imported files are deleted; files
/// that can't be read are moved to `Import/Failed/` with a `.txt` note saying why.
@MainActor
final class TaskImporter {
    static let pollInterval: Duration = .seconds(20)

    static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Tidal/Import", directoryHint: .isDirectory)
    }
    static var failedFolder: URL { folder.appending(path: "Failed", directoryHint: .isDirectory) }
    static var ledgerURL: URL {
        URL.applicationSupportDirectory.appending(path: "Tidal/import-ledger.json")
    }

    private let container: ModelContainer
    private var pollTask: Task<Void, Never>?

    init(container: ModelContainer) {
        self.container = container
    }

    /// Creates the folder, imports anything already waiting, then keeps checking.
    func start() {
        guard pollTask == nil else { return }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.importPending()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Imports every waiting file. Returns how many tasks were added.
    @discardableResult
    func importPending() -> Int {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: Self.folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { return 0 }
        let files = urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { return 0 }

        let context = container.mainContext
        var ledger = ImportLedger.load(from: Self.ledgerURL)
        var added = 0
        var finished: [URL] = []

        for file in files {
            let batch: ImportBatch
            do {
                batch = try ImportBatch.decode(Data(contentsOf: file))
            } catch {
                quarantine(file, reason: (error as? ImportBatch.Problem)?.description ?? error.localizedDescription)
                continue
            }
            for request in ledger.unseen(batch.tasks) {
                // Re-fetch so a `#NewProject` created by an earlier task in this run is reused.
                let projects = (try? context.fetch(FetchDescriptor<Project>())) ?? []
                let parsed = QuickAddParser().parse(request.text)
                if let task = TaskFactory.create(from: parsed, defaults: ComposerDefaults(),
                                                 overrides: ComposerOverrides(), projects: projects,
                                                 context: context) {
                    if let notes = request.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                        task.notes = notes
                    }
                    added += 1
                }
                ledger.record(request.id)
            }
            finished.append(file)
        }

        // Save the tasks first, then the ledger, then remove the files. If anything fails
        // part-way, the inserted tasks are still in the context (autosave retries) and the
        // ledger stops them being added a second time.
        if added > 0 { try? context.save() }
        ledger.prune()
        try? ledger.save(to: Self.ledgerURL)
        for file in finished { try? fm.removeItem(at: file) }
        return added
    }

    private func quarantine(_ file: URL, reason: String) {
        let fm = FileManager.default
        try? fm.createDirectory(at: Self.failedFolder, withIntermediateDirectories: true)
        let stamp = Int(Date().timeIntervalSince1970)
        let target = Self.failedFolder.appending(path: "\(stamp)-\(file.lastPathComponent)")
        do {
            try fm.moveItem(at: file, to: target)
            try? Data("\(reason)\n".utf8).write(to: target.appendingPathExtension("txt"))
        } catch {
            // Couldn't move it: delete so it isn't retried (and reported) every 20 seconds.
            try? fm.removeItem(at: file)
        }
    }

    static func revealFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([folder])
    }
}
