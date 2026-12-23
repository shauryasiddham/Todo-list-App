import Foundation

/// One task dropped into Tidal's import folder by another tool (for example an
/// email-to-tasks script).
///
/// `text` is ordinary quick-add text, so `Maths worksheet fri #School p2` works exactly
/// as if it had been typed. `id` is chosen by the sender and must be stable: Tidal adds
/// each `id` once and ignores it after that, so re-sending the same email never creates
/// a second task.
public struct ImportRequest: Codable, Equatable, Sendable {
    public var id: String
    public var text: String
    /// Optional description for the task (e.g. "From: Mr Tan, subject: Worksheet 3").
    public var notes: String?

    public init(id: String, text: String, notes: String? = nil) {
        self.id = id
        self.text = text
        self.notes = notes
    }
}

/// The contents of one `.json` file in the import folder:
///
/// ```json
/// { "version": 1,
///   "tasks": [ { "id": "gmail-18c2f…-0", "text": "Maths worksheet 3 fri #School", "notes": "From Mr Tan" } ] }
/// ```
public struct ImportBatch: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let maxTasks = 200
    public static let maxIDLength = 200
    public static let maxTextLength = 500
    public static let maxNotesLength = 5_000

    public var version: Int
    public var tasks: [ImportRequest]

    public init(version: Int = ImportBatch.currentVersion, tasks: [ImportRequest]) {
        self.version = version
        self.tasks = tasks
    }

    public enum Problem: Error, Equatable, CustomStringConvertible {
        case notJSON
        case unsupportedVersion(Int)
        case tooManyTasks(Int)
        case invalidTask(index: Int, reason: String)

        public var description: String {
            switch self {
            case .notJSON:
                "The file is not valid import JSON ({\"version\": 1, \"tasks\": [...]})."
            case .unsupportedVersion(let v):
                "Version \(v) is not supported; this Tidal reads version \(ImportBatch.currentVersion)."
            case .tooManyTasks(let n):
                "\(n) tasks in one file; the limit is \(ImportBatch.maxTasks)."
            case .invalidTask(let index, let reason):
                "Task \(index + 1): \(reason)"
            }
        }
    }

    /// Decodes and checks a file. A file with any invalid task is rejected as a whole,
    /// so a half-broken sender never produces half an import.
    public static func decode(_ data: Data) throws -> ImportBatch {
        let batch: ImportBatch
        do {
            batch = try JSONDecoder().decode(ImportBatch.self, from: data)
        } catch {
            throw Problem.notJSON
        }
        guard batch.version == currentVersion else { throw Problem.unsupportedVersion(batch.version) }
        guard batch.tasks.count <= maxTasks else { throw Problem.tooManyTasks(batch.tasks.count) }
        for (index, task) in batch.tasks.enumerated() {
            let id = task.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let text = task.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if id.isEmpty { throw Problem.invalidTask(index: index, reason: "\"id\" is empty.") }
            if id.count > maxIDLength {
                throw Problem.invalidTask(index: index, reason: "\"id\" is longer than \(maxIDLength) characters.")
            }
            if text.isEmpty { throw Problem.invalidTask(index: index, reason: "\"text\" is empty.") }
            if text.count > maxTextLength {
                throw Problem.invalidTask(index: index, reason: "\"text\" is longer than \(maxTextLength) characters.")
            }
            if let notes = task.notes, notes.count > maxNotesLength {
                throw Problem.invalidTask(index: index, reason: "\"notes\" is longer than \(maxNotesLength) characters.")
            }
        }
        return batch
    }
}

/// Remembers which import ids have already been added, so each is added only once.
/// Stored as a small JSON file next to the database. Entries older than `keepDays`
/// are forgotten so the file can't grow forever.
public struct ImportLedger: Codable, Equatable, Sendable {
    public static let keepDays = 400

    /// id → when it was imported.
    public private(set) var entries: [String: Date]

    public init(entries: [String: Date] = [:]) {
        self.entries = entries
    }

    public func contains(_ id: String) -> Bool {
        entries[Self.key(id)] != nil
    }

    public mutating func record(_ id: String, at date: Date = Date()) {
        entries[Self.key(id)] = date
    }

    /// The requests not imported before, in order, without repeats inside the batch.
    public func unseen(_ requests: [ImportRequest]) -> [ImportRequest] {
        var seen = Set<String>()
        return requests.filter { request in
            let key = Self.key(request.id)
            guard entries[key] == nil, !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
    }

    public mutating func prune(now: Date = Date(), keepDays: Int = ImportLedger.keepDays) {
        let cutoff = now.addingTimeInterval(-Double(keepDays) * 86_400)
        entries = entries.filter { $0.value >= cutoff }
    }

    /// A missing or unreadable file counts as an empty ledger.
    public static func load(from url: URL) -> ImportLedger {
        guard let data = try? Data(contentsOf: url) else { return ImportLedger() }
        return (try? JSONDecoder.ledger.decode(ImportLedger.self, from: data)) ?? ImportLedger()
    }

    public func save(to url: URL) throws {
        let data = try JSONEncoder.ledger.encode(self)
        try data.write(to: url, options: .atomic)
    }

    static func key(_ id: String) -> String {
        id.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private extension JSONDecoder {
    static var ledger: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

private extension JSONEncoder {
    static var ledger: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }
}
