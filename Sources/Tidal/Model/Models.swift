import Foundation
import SwiftData
import TidalCore

/// A project (Todoist-style), optionally nested under another project.
@Model
final class Project {
    var uuid: UUID = UUID()
    var name: String = ""
    var colorKey: String = ProjectColor.berry.rawValue
    /// The built-in Inbox. There is exactly one.
    var isInbox: Bool = false
    var isFavorite: Bool = false
    var isArchived: Bool = false
    var isExpanded: Bool = true
    var viewModeRaw: String = ViewMode.list.rawValue
    /// "" = app theme, "auto" = generated from the project colour, otherwise a theme UUID.
    var themeKey: String = ""
    var sortIndex: Double = 0
    var createdAt: Date = Date.now

    var parent: Project?

    @Relationship(deleteRule: .cascade, inverse: \Project.parent)
    var children: [Project] = []

    @Relationship(deleteRule: .cascade, inverse: \TaskSection.project)
    var sections: [TaskSection] = []

    @Relationship(deleteRule: .cascade, inverse: \TaskItem.project)
    var tasks: [TaskItem] = []

    init(name: String, color: ProjectColor, parent: Project? = nil, isInbox: Bool = false) {
        self.uuid = UUID()
        self.name = name
        self.colorKey = color.rawValue
        self.parent = parent
        self.isInbox = isInbox
        self.createdAt = .now
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
        self.viewModeRaw = Prefs.defaultViewMode.rawValue
    }

    var color: ProjectColor { ProjectColor(rawValue: colorKey) ?? .berry }

    var viewMode: ViewMode {
        get { ViewMode(rawValue: viewModeRaw) ?? .list }
        set { viewModeRaw = newValue.rawValue }
    }

    var sortedSections: [TaskSection] { sections.sorted { $0.sortIndex < $1.sortIndex } }
    var sortedChildren: [Project] { children.filter { !$0.isArchived }.sorted { $0.sortIndex < $1.sortIndex } }

    /// Lower-cased letters and digits only, so `#sideproject` matches "Side Project".
    var matchKey: String { Self.matchKey(name) }

    static func matchKey(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}

enum ViewMode: String, CaseIterable, Identifiable {
    case list, board
    var id: String { rawValue }
    var title: String { self == .list ? "List" : "Board" }
    var symbol: String { self == .list ? "list.bullet" : "rectangle.split.3x1" }
}

@Model
final class TaskSection {
    var uuid: UUID = UUID()
    var name: String = ""
    var sortIndex: Double = 0
    var isCollapsed: Bool = false
    var project: Project?

    @Relationship(deleteRule: .nullify, inverse: \TaskItem.section)
    var tasks: [TaskItem] = []

    init(name: String, project: Project) {
        self.uuid = UUID()
        self.name = name
        self.project = project
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
    }
}

/// A task. Sub-tasks are tasks with a `parent`.
@Model
final class TaskItem {
    var uuid: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now
    var dueDate: Date?
    var hasTime: Bool = false
    /// Canonical recurrence text, e.g. "every mon". Parsed with `RecurrenceRule`.
    var recurrenceText: String?
    /// A `ReminderChoice` raw value. Nil (the default for every existing task) means Automatic.
    var reminderRaw: String?
    /// Todoist-style: 1 = highest … 4 = none.
    var priority: Int = 4
    var isDone: Bool = false
    var completedAt: Date?
    var sortIndex: Double = 0

    var project: Project?
    var section: TaskSection?
    var parent: TaskItem?

    @Relationship(deleteRule: .cascade, inverse: \TaskItem.parent)
    var subtasks: [TaskItem] = []

    @Relationship(deleteRule: .cascade, inverse: \TaskComment.task)
    var comments: [TaskComment] = []

    init(title: String, project: Project?, section: TaskSection? = nil, parent: TaskItem? = nil,
         dueDate: Date? = nil, hasTime: Bool = false, priority: Int = 4, recurrence: RecurrenceRule? = nil) {
        self.uuid = UUID()
        self.title = title
        self.project = project
        self.section = section
        self.parent = parent
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.priority = priority
        self.recurrenceText = recurrence?.text
        self.createdAt = .now
        self.sortIndex = Date.now.timeIntervalSinceReferenceDate
    }

    var recurrence: RecurrenceRule? {
        get { recurrenceText.flatMap(RecurrenceRule.init) }
        set { recurrenceText = newValue?.text }
    }

    var reminder: ReminderChoice {
        get { reminderRaw.flatMap(ReminderChoice.init(rawValue:)) ?? .automatic }
        set { reminderRaw = newValue == .automatic ? nil : newValue.rawValue }
    }

    var sortedSubtasks: [TaskItem] { subtasks.sorted { $0.sortIndex < $1.sortIndex } }
    var openSubtaskCount: Int { subtasks.filter { !$0.isDone }.count }
}

@Model
final class TaskComment {
    var uuid: UUID = UUID()
    var text: String = ""
    var createdAt: Date = Date.now
    var task: TaskItem?

    init(text: String, task: TaskItem) {
        self.uuid = UUID()
        self.text = text
        self.task = task
        self.createdAt = .now
    }
}

/// One row per completion. Drives Karma, streaks and charts, and outlives deleted tasks.
@Model
final class CompletionLog {
    var date: Date = Date.now
    var title: String = ""
    var taskUUID: UUID?

    init(title: String, taskUUID: UUID?) {
        self.date = .now
        self.title = title
        self.taskUUID = taskUUID
    }
}

enum TidalStore {
    static let schema = Schema([Project.self, TaskSection.self, TaskItem.self, TaskComment.self, CompletionLog.self])

    /// ~/Library/Application Support/Tidal/Tidal2.store
    @MainActor
    static func makeContainer() -> ModelContainer {
        if Snapshot.isRequested { return makeTemporaryContainer() }
        let dir = URL.applicationSupportDirectory.appending(path: "Tidal", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let config = ModelConfiguration(
            schema: schema,
            url: dir.appending(path: "Tidal2.store"),
            cloudKitDatabase: .none
        )
        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            ensureInbox(in: container.mainContext)
            return container
        } catch {
            fatalError("Could not open the Tidal database: \(error)")
        }
    }

    /// In memory only: used for screenshots, never touches the real database.
    @MainActor
    static func makeTemporaryContainer() -> ModelContainer {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        guard let container = try? ModelContainer(for: schema, configurations: [config]) else {
            fatalError("Could not create a temporary database.")
        }
        ensureInbox(in: container.mainContext)
        return container
    }

    @MainActor
    static func ensureInbox(in context: ModelContext) {
        let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.isInbox })
        if ((try? context.fetchCount(descriptor)) ?? 0) == 0 {
            let inbox = Project(name: "Inbox", color: .slate, isInbox: true)
            inbox.sortIndex = -1
            context.insert(inbox)
            try? context.save()
        }
    }

    @MainActor
    static func inbox(in context: ModelContext) -> Project? {
        var descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.isInbox })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
