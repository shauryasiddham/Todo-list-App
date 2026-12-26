import SwiftData
import SwiftUI
import TidalCore

/// Right-click / "⋯" menu for a task.
struct TaskContextMenu: View {
    let task: TaskItem

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query(sort: \Project.sortIndex) private var projects: [Project]

    var body: some View {
        Button("Open") { withAnimation(.tidal) { app.detailTaskID = task.persistentModelID } }
        Button(task.isDone ? "Mark as Not Done" : "Complete") { app.toggle(task, in: context) }
        Divider()
        if task.dueDate != nil {
            Menu("Remind Me") {
                ForEach(ReminderChoice.options(hasTime: task.hasTime)) { option in
                    Button(option.title) { task.reminder = option }
                }
            }
        }
        Menu("Due Date") { DateMenuItems { TaskOps.schedule(task, $0) } }
        Menu("Priority") { PriorityMenuItems { p in withAnimation(.tidal) { task.priority = p } } }
        Menu("Move To") {
            ForEach(projects.filter { !$0.isArchived }) { project in
                Button(project.name) { TaskOps.move(task, to: project, section: nil) }
                if !project.sections.isEmpty {
                    ForEach(project.sortedSections) { section in
                        Button("    \(project.name) / \(section.name)") { TaskOps.move(task, to: project, section: section) }
                    }
                }
            }
        }
        Button("Duplicate") { TaskOps.duplicate(task, in: context) }
        Divider()
        Button("Delete", role: .destructive) {
            app.delete(task, in: context)
        }
    }
}

/// Small task mutations shared by rows, cards, menus and keyboard shortcuts.
@MainActor
enum TaskOps {
    static func schedule(_ task: TaskItem, _ date: Date?) {
        withAnimation(.tidal) {
            if let date, task.hasTime, let old = task.dueDate {
                // Keep the time of day when moving to another day.
                let t = Calendar.current.dateComponents([.hour, .minute], from: old)
                task.dueDate = Calendar.current.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: date)
            } else {
                task.dueDate = date
                if date == nil { task.hasTime = false; task.recurrenceText = nil }
            }
        }
        if date != nil { ReminderScheduler.shared.dateWasSet() }
    }

    static func move(_ task: TaskItem, to project: Project, section: TaskSection?) {
        withAnimation(.tidal) {
            task.project = project
            task.section = section
            for sub in task.subtasks {
                sub.project = project
                sub.section = section
            }
        }
    }

    static func duplicate(_ task: TaskItem, in context: ModelContext) {
        let copy = TaskItem(title: task.title, project: task.project, section: task.section, parent: task.parent,
                            dueDate: task.dueDate, hasTime: task.hasTime, priority: task.priority, recurrence: task.recurrence)
        copy.notes = task.notes
        copy.reminderRaw = task.reminderRaw
        copy.sortIndex = task.sortIndex + 0.0001
        withAnimation(.tidal) { context.insert(copy) }
    }

    static func tasks(for ids: [String], in context: ModelContext) -> [TaskItem] {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        guard !uuids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { uuids.contains($0.uuid) })
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Drop onto a row: move the dragged tasks just above it, into its project/section.
    static func move(_ ids: [String], before target: TaskItem, in context: ModelContext) -> Bool {
        let dragged = tasks(for: ids, in: context).filter { $0 != target }
        guard !dragged.isEmpty else { return false }
        withAnimation(.tidal) {
            for (offset, task) in dragged.enumerated() {
                task.parent = target.parent
                task.project = target.project
                task.section = target.section
                task.sortIndex = target.sortIndex - 0.001 * Double(dragged.count - offset)
            }
        }
        return true
    }

    /// Drop onto a section header, board column or project.
    static func move(_ ids: [String], to project: Project?, section: TaskSection?, in context: ModelContext) -> Bool {
        let dragged = tasks(for: ids, in: context)
        guard let project, !dragged.isEmpty else { return false }
        for task in dragged {
            task.parent = nil
            move(task, to: project, section: section)
        }
        return true
    }

    /// Drop onto a day in Upcoming.
    static func reschedule(_ ids: [String], to day: Date, in context: ModelContext) -> Bool {
        let dragged = tasks(for: ids, in: context)
        guard !dragged.isEmpty else { return false }
        for task in dragged { schedule(task, day) }
        return true
    }
}

extension String {
    var firstNonEmptyLine: String? {
        for line in split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty, trimmed != SampleData.marker { return trimmed }
        }
        return nil
    }
}
