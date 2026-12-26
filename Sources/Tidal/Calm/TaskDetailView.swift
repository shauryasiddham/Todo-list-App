import SwiftData
import SwiftUI
import TidalCore

/// Everything about one task. The same view grows inside a card, sits in the side panel,
/// or fills the pop-up.
struct TaskDetailView: View {
    @Bindable var task: TaskItem
    let showsTitle: Bool

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @State private var newSubtask = ""
    @State private var newComment = ""

    init(task: TaskItem, showsTitle: Bool) {
        self.task = task
        self.showsTitle = showsTitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsTitle { title }
            properties.padding(.leading, -7)
            notes
            if task.parent == nil { subtasks }
            comments
            actions
        }
        .font(p.body(14))
        .foregroundStyle(p.text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let parent = task.parent {
                Button(parent.title) { app.detailTaskID = parent.persistentModelID }
                    .buttonStyle(QuietButton())
            }
            TextField("Task name", text: $task.title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(p.heading(23))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var properties: some View {
        FlowLayout(spacing: 6) {
            DateButton(date: task.dueDate, hasTime: task.hasTime, recurrence: task.recurrence, onChange: setDate)
            PriorityMenu(priority: task.priority) { value in withAnimation(.tidal) { task.priority = value } }
            if task.parent == nil {
                ProjectMenu(title: projectTitle, isSet: task.project?.isInbox == false) { project, section in
                    moveTo(project, section)
                }
            }
            if task.dueDate != nil {
                ReminderMenu(choice: task.reminder, hasTime: task.hasTime) { task.reminder = $0 }
            }
            if let rule = task.recurrence {
                Text("Repeats \(rule.spoken)")
                    .font(p.body(13))
                    .foregroundStyle(p.quiet)
                    .padding(.horizontal, 7)
            }
        }
    }

    private var projectTitle: String {
        guard let project = task.project, !project.isInbox else { return "Inbox" }
        return project.name + (task.section.map { " / \($0.name)" } ?? "")
    }

    private func setDate(_ date: Date?, _ hasTime: Bool, _ rule: RecurrenceRule?) {
        withAnimation(.tidal) {
            task.dueDate = date
            task.hasTime = hasTime
            task.recurrence = rule
        }
        if !ReminderChoice.options(hasTime: hasTime).contains(task.reminder) { task.reminder = .automatic }
        if date != nil { ReminderScheduler.shared.dateWasSet() }
    }

    private func moveTo(_ project: Project, _ section: TaskSection?) {
        let oldProject = task.project, oldSection = task.section
        guard oldProject != project || oldSection != section else { return }
        TaskOps.move(task, to: project, section: section)
        app.say("Moved to \(project.isInbox ? "Inbox" : project.name).") {
            if let oldProject { TaskOps.move(task, to: oldProject, section: oldSection) }
        }
    }

    private var notes: some View {
        TextField("Notes", text: $task.notes, prompt: prompt("Notes"), axis: .vertical)
            .textFieldStyle(.plain)
            .lineSpacing(3)
            .lineLimit(1...24)
    }

    private func prompt(_ text: String) -> Text {
        Text(text).foregroundStyle(p.quiet)
    }

    // MARK: Sub-tasks

    private var subtasks: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(task.sortedSubtasks.filter(app.isVisible)) { sub in
                SubtaskLine(task: sub)
            }
            TextField("Add a sub-task", text: $newSubtask, prompt: prompt("Add a sub-task"))
                .textFieldStyle(.plain)
                .padding(.leading, 27)
                .onSubmit(addSubtask)
        }
    }

    private func addSubtask() {
        let parsed = QuickAddParser().parse(newSubtask)
        let made = TaskFactory.create(from: parsed, defaults: ComposerDefaults(project: task.project, section: task.section, parent: task),
                                      overrides: ComposerOverrides(), projects: [], context: context)
        if made != nil { newSubtask = "" }
    }

    // MARK: Comments

    private var comments: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(task.comments.sorted { $0.createdAt < $1.createdAt }) { comment in
                CommentLine(comment: comment)
            }
            TextField("Write a comment", text: $newComment, prompt: prompt("Write a comment"), axis: .vertical)
                .textFieldStyle(.plain)
                .onSubmit(addComment)
        }
    }

    private func addComment() {
        let text = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        withAnimation(.tidal) { context.insert(TaskComment(text: text, task: task)) }
        newComment = ""
    }

    private var actions: some View {
        HStack(spacing: 18) {
            Button("Close") { app.closeTask() }
            Button("Delete") { app.delete(task, in: context) }
        }
        .buttonStyle(QuietButton())
        .padding(.bottom, 2)
    }
}

private struct SubtaskLine: View {
    @Bindable var task: TaskItem

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @State private var hovering = false

    init(task: TaskItem) { self.task = task }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            CheckCircle(checked: task.isDone, tint: p.priority(task.priority), size: 16, label: "Complete \(task.title)") {
                withAnimation(.tidalPop) {
                    task.isDone.toggle()
                    task.completedAt = task.isDone ? .now : nil
                }
                if task.isDone { Feedback.completed() }
            }
            .padding(.top, 1)
            TextField("Sub-task", text: $task.title, axis: .vertical)
                .textFieldStyle(.plain)
                .foregroundStyle(task.isDone ? p.quiet : p.text)
            if let due = task.dueDate {
                Text(DueFormatter.shared.dayLabel(for: due)).font(p.body(12.5)).foregroundStyle(p.quiet)
            }
            Button("Delete") { app.delete(task, in: context) }
                .buttonStyle(QuietButton())
                .font(p.body(12.5))
                .opacity(hovering ? 1 : 0)
        }
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .contextMenu { TaskContextMenu(task: task) }
    }
}

private struct CommentLine: View {
    let comment: TaskComment

    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(comment.text)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Text(comment.createdAt.formatted(.relative(presentation: .named))).foregroundStyle(p.quiet)
                Button("Delete") { withAnimation(.tidal) { context.delete(comment) } }
                    .buttonStyle(QuietButton())
                    .opacity(hovering ? 1 : 0)
            }
            .font(p.body(12.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .onHover { hovering = $0 }
    }
}

/// Grey text that darkens under the pointer.
struct QuietButton: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, isOn: isOn)
    }

    private struct Label: View {
        let configuration: Configuration
        let isOn: Bool
        @Environment(\.palette) private var p
        @State private var hovering = false

        var body: some View {
            configuration.label
                .foregroundStyle(isOn || hovering ? p.text : p.quiet)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(.rect)
                .onHover { hovering = $0 }
                .animation(Motion.quick, value: hovering)
        }
    }
}
