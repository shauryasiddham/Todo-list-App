import SwiftData
import SwiftUI
import TidalCore

/// One Todoist-style task row: priority ring, title, description preview, meta line,
/// hover actions, and indented open sub-tasks underneath.
struct TaskRowView: View {
    let task: TaskItem
    var showProject = true
    var showDate = true
    var depth = 0

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @AppStorage(Prefs.showDescription) private var showDescription = true
    @AppStorage(Prefs.showProject) private var prefShowProject = true
    @AppStorage(Prefs.showSubtaskCount) private var showSubtaskCount = true
    @AppStorage(Prefs.showCommentCount) private var showCommentCount = true

    @State private var hovering = false
    @State private var showSubtasks = true

    var body: some View {
        VStack(spacing: 0) {
            row
            if showSubtasks, depth < 3 {
                ForEach(task.sortedSubtasks.filter { !$0.isDone || app.pendingCompletion.contains($0.uuid) }) { sub in
                    TaskRowView(task: sub, showProject: false, showDate: true, depth: depth + 1)
                }
            }
        }
    }

    private var row: some View {
        let checked = app.isChecked(task)
        let pending = checked && !task.isDone
        let slide = Prefs.effect == .slide

        return HStack(alignment: .top, spacing: 10) {
            if !task.subtasks.isEmpty {
                Button {
                    withAnimation(.tidal) { showSubtasks.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(showSubtasks ? 90 : 0))
                        .frame(width: 10, height: 18)
                }
                .buttonStyle(.plain)
                .padding(.leading, -18)
            }

            PriorityCheck(task: task)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title.isEmpty ? "Untitled" : task.title)
                    .font(theme.sized(layout.titleSize))
                    .foregroundStyle(checked ? .secondary : .primary)
                    .strikethrough(checked, color: .secondary)
                    .lineLimit(3)

                if showDescription, let line = task.notes.firstNonEmptyLine {
                    Text(line)
                        .font(theme.sized(layout.metaSize))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                meta
            }

            Spacer(minLength: 8)

            if hovering && !checked {
                hoverActions
                    .transition(.opacity)
            }
        }
        .padding(.vertical, layout.rowSpacing)
        .padding(.horizontal, 10)
        .padding(.leading, CGFloat(Double(depth) * layout.subtaskIndent))
        .background {
            RoundedRectangle(cornerRadius: theme.cornerRadius * 0.6, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.045 : 0))
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.isCrisp ? theme.hairline : Color.primary.opacity(0.07))
                .frame(height: 0.5)
                .padding(.leading, CGFloat(layout.checkboxSize + 20 + Double(depth) * layout.subtaskIndent))
        }
        .contentShape(.rect)
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) { hovering = inside }
            if inside { app.hoveredTaskID = task.persistentModelID }
            else if app.hoveredTaskID == task.persistentModelID { app.hoveredTaskID = nil }
        }
        .onTapGesture { app.detailTaskID = task.persistentModelID }
        .opacity(pending ? (slide ? 0.35 : 0.6) : 1)
        .offset(x: pending && slide ? 24 : 0)
        .animation(.tidal, value: checked)
        .draggable(task.uuid.uuidString) {
            Text(task.title)
                .font(theme.bodyFont)
                .padding(8)
                .themedSurface(theme)
        }
        .dropDestination(for: String.self) { ids, _ in
            return TaskOps.move(ids, before: task, in: context)
        }
        .contextMenu { TaskContextMenu(task: task) }
    }

    @ViewBuilder
    private var meta: some View {
        let hasDate = showDate && task.dueDate != nil
        let subCount = task.subtasks.count
        let comments = task.comments.count
        let projectVisible = showProject && prefShowProject && task.project != nil && task.parent == nil

        if hasDate || (showSubtaskCount && subCount > 0) || (showCommentCount && comments > 0) || projectVisible {
            HStack(spacing: 10) {
                if hasDate, let due = task.dueDate {
                    DateChip(date: due, hasTime: task.hasTime, recurring: task.recurrenceText != nil)
                }
                if showSubtaskCount && subCount > 0 {
                    Label("\(subCount - task.openSubtaskCount)/\(subCount)", systemImage: "arrow.triangle.branch")
                        .labelStyle(.titleAndIcon)
                        .font(theme.metaFont)
                        .foregroundStyle(.secondary)
                }
                if showCommentCount && comments > 0 {
                    Label("\(comments)", systemImage: "text.bubble")
                        .font(theme.metaFont)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if projectVisible, let project = task.project {
                    HStack(spacing: 3) {
                        Text(project.isInbox ? "Inbox" : project.name)
                            .font(theme.metaFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let section = task.section {
                            Text("/ \(section.name)")
                                .font(theme.metaFont)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        if project.isInbox {
                            Image(systemName: "tray").font(.system(size: 10)).foregroundStyle(.secondary)
                        } else {
                            ProjectDot(color: project.color.color, size: 10)
                        }
                    }
                }
            }
        }
    }

    private var hoverActions: some View {
        HStack(spacing: 2) {
            iconButton("pencil", help: "Edit") { app.detailTaskID = task.persistentModelID }
            Menu {
                DateMenuItems { TaskOps.schedule(task, $0) }
            } label: {
                Image(systemName: "calendar").frame(width: 24, height: 22)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .help("Set due date")
            Menu {
                TaskContextMenu(task: task)
            } label: {
                Image(systemName: "ellipsis").frame(width: 24, height: 22)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
        }
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 24, height: 22).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Right-click / "⋯" menu for a task.
struct TaskContextMenu: View {
    let task: TaskItem

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query(sort: \Project.sortIndex) private var projects: [Project]

    var body: some View {
        Button("Open") { app.detailTaskID = task.persistentModelID }
        Button(task.isDone ? "Mark as Not Done" : "Complete") { app.toggle(task, in: context) }
        Divider()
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
            if app.detailTaskID == task.persistentModelID { app.detailTaskID = nil }
            withAnimation(.tidal) { context.delete(task) }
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
