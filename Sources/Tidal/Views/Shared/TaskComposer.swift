import AppKit
import SwiftData
import SwiftUI
import TidalCore

/// Where a new task goes when the text doesn't say otherwise.
struct ComposerDefaults {
    var project: Project?
    var section: TaskSection?
    var parent: TaskItem?
    var dueDate: Date?
}

/// Creates tasks from quick-add text, resolving `#project` and `/section`.
@MainActor
enum TaskFactory {
    static func matchProject(_ tag: String, in projects: [Project]) -> Project? {
        let key = Project.matchKey(tag)
        guard !key.isEmpty else { return nil }
        let live = projects.filter { !$0.isArchived }
        if let exact = live.first(where: { $0.matchKey == key }) { return exact }
        let prefixed = live.filter { $0.matchKey.hasPrefix(key) }
        return prefixed.count == 1 ? prefixed[0] : nil
    }

    static func matchSection(_ tag: String, in project: Project?) -> TaskSection? {
        guard let project else { return nil }
        let key = Project.matchKey(tag)
        return project.sections.first { Project.matchKey($0.name) == key }
            ?? project.sections.first { Project.matchKey($0.name).hasPrefix(key) }
    }

    static func displayName(for tag: String) -> String {
        let spaced = tag.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    @discardableResult
    static func create(from parsed: ParsedTask, defaults: ComposerDefaults, overrides: ComposerOverrides,
                       projects: [Project], context: ModelContext) -> TaskItem? {
        let title = parsed.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var project = overrides.project ?? defaults.project
        var section = overrides.project == nil ? defaults.section : nil
        if let tag = parsed.projectTag {
            if let found = matchProject(tag, in: projects) {
                project = found
            } else {
                let created = Project(name: displayName(for: tag), color: .next(after: projects.count))
                context.insert(created)
                project = created
            }
            section = nil
        }
        if project == nil { project = TidalStore.inbox(in: context) }
        if let tag = parsed.sectionTag {
            if let found = matchSection(tag, in: project) {
                section = found
            } else if let project {
                let created = TaskSection(name: displayName(for: tag), project: project)
                context.insert(created)
                section = created
            }
        }

        let due: Date? = overrides.dateSet ? overrides.date : (parsed.dueDate ?? defaults.dueDate)
        let task = TaskItem(
            title: title,
            project: defaults.parent?.project ?? project,
            section: defaults.parent?.section ?? section,
            parent: defaults.parent,
            dueDate: due,
            hasTime: overrides.dateSet ? false : parsed.hasTime,
            priority: overrides.priority ?? parsed.priority,
            recurrence: parsed.recurrence
        )
        task.reminder = overrides.reminder
        withAnimation(.tidal) { context.insert(task) }
        if due != nil { ReminderScheduler.shared.dateWasSet() }
        return task
    }
}

/// Choices made with the chips under the composer, which win over typed text.
struct ComposerOverrides {
    var dateSet = false
    var date: Date?
    var priority: Int?
    var project: Project?
    var section: TaskSection?
    var recurrence: RecurrenceRule?
    var reminder: ReminderChoice = .automatic
}
