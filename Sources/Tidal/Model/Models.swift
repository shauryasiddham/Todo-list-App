import Foundation
import SwiftData

/// A single to-do. (Named `TodoItem` to avoid clashing with Swift Concurrency's `Task`.)
@Model
final class TodoItem {
    /// Stable identity used for drag & drop between views.
    var uuid: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now
    var dueDate: Date?
    var hasTime: Bool = false
    /// 0 = none, 1 = highest, 2 = medium, 3 = low.
    var priority: Int = 0
    var isDone: Bool = false
    var completedAt: Date?
    /// Manual ordering. New tasks use a timestamp so they land at the bottom.
    var sortIndex: Double = 0

    var group: TodoGroup?
    var section: TodoSection?

    init(
        title: String,
        notes: String = "",
        dueDate: Date? = nil,
        hasTime: Bool = false,
        priority: Int = 0,
        group: TodoGroup? = nil
    ) {
        self.uuid = UUID()
        self.title = title
        self.notes = notes
        self.createdAt = .now
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.priority = priority
        self.group = group
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
    }
}

/// A user-made group (project) with its own colour and symbol.
@Model
final class TodoGroup {
    var uuid: UUID = UUID()
    var name: String = ""
    var colorKey: String = GroupColor.blue.rawValue
    var symbol: String = "circle.fill"
    var sortIndex: Double = 0
    var createdAt: Date = Date.now

    // Deleting a group moves its tasks back to the Inbox rather than destroying them.
    @Relationship(deleteRule: .nullify, inverse: \TodoItem.group)
    var items: [TodoItem] = []

    @Relationship(deleteRule: .cascade, inverse: \TodoSection.group)
    var sections: [TodoSection] = []

    init(name: String, color: GroupColor, symbol: String) {
        self.uuid = UUID()
        self.name = name
        self.colorKey = color.rawValue
        self.symbol = symbol
        self.createdAt = .now
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
    }

    var color: GroupColor { GroupColor(rawValue: colorKey) ?? .blue }

    var sortedSections: [TodoSection] { sections.sorted { $0.sortIndex < $1.sortIndex } }

    /// Lower-cased alphanumerics only, so `#sideproject` matches "Side Project".
    var matchKey: String { Self.matchKey(name) }

    static func matchKey(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}

/// An optional heading inside a group.
@Model
final class TodoSection {
    var uuid: UUID = UUID()
    var name: String = ""
    var sortIndex: Double = 0
    var group: TodoGroup?

    @Relationship(deleteRule: .nullify, inverse: \TodoItem.section)
    var items: [TodoItem] = []

    init(name: String, group: TodoGroup) {
        self.uuid = UUID()
        self.name = name
        self.group = group
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
    }
}

enum TidalStore {
    static let schema = Schema([TodoItem.self, TodoGroup.self, TodoSection.self])

    /// ~/Library/Application Support/Tidal/Tidal.store
    static func makeContainer() -> ModelContainer {
        let dir = URL.applicationSupportDirectory.appending(path: "Tidal", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let config = ModelConfiguration(
            schema: schema,
            url: dir.appending(path: "Tidal.store"),
            cloudKitDatabase: .none  // local only: no account, no network
        )
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not open the Tidal database: \(error)")
        }
    }
}
