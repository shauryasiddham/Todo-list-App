import SwiftData
import SwiftUI
import TidalCore

/// Todoist-style task modal on glass: content on the left, properties on the right.
struct TaskDetailSheet: View {
    @Bindable var task: TaskItem
    let onClose: () -> Void

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @Query(sort: \Project.sortIndex) private var projects: [Project]

    @State private var newComment = ""
    @State private var addingSubtask = false
    @State private var recurrenceDraft = ""

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider().opacity(0.5)
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        titleBlock
                        subtasks
                        comments
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity)

                Divider().opacity(0.5)

                properties
                    .frame(width: 250)
            }
        }
        .frame(width: CGFloat(layout.detailWidth), height: CGFloat(layout.detailHeight))
        .background(ThemedBackground().opacity(0.35))
        .onAppear { recurrenceDraft = task.recurrenceText ?? "" }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 6) {
            if let project = task.project {
                Image(systemName: project.isInbox ? "tray" : "number")
                    .foregroundStyle(project.isInbox ? .secondary : project.color.color)
                Text(project.isInbox ? "Inbox" : project.name).font(theme.metaFont)
                if let section = task.section {
                    Text("/ \(section.name)").font(theme.metaFont).foregroundStyle(.secondary)
                }
            }
            if let parent = task.parent {
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                Button(parent.title) { app.detailTaskID = parent.persistentModelID }
                    .buttonStyle(.plain)
                    .font(theme.metaFont)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                TaskContextMenu(task: task)
            } label: {
                Image(systemName: "ellipsis").frame(width: 26, height: 22)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .fixedSize()
            Button(action: onClose) {
                Image(systemName: "xmark").frame(width: 26, height: 22)
            }
            .buttonStyle(.glass)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: Left column

    private var titleBlock: some View {
        HStack(alignment: .top, spacing: 12) {
            PriorityCheck(task: task, size: 22)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 8) {
                TextField("Task name", text: $task.title, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(theme.scaled(20, .semibold))
                    .lineLimit(1...4)
                ZStack(alignment: .topLeading) {
                    if task.notes.isEmpty {
                        Label("Description", systemImage: "text.alignleft")
                            .font(theme.bodyFont)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 1)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $task.notes)
                        .font(theme.bodyFont)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 60)
                        .padding(.leading, -5)
                }
            }
        }
    }

    private var subtasks: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !task.subtasks.isEmpty {
                let done = task.subtasks.count - task.openSubtaskCount
                HStack {
                    Text("Sub-tasks").font(theme.headlineFont)
                    Text("\(done)/\(task.subtasks.count)").font(theme.metaFont).foregroundStyle(.secondary)
                    Spacer()
                }
                ProgressView(value: Double(done), total: Double(max(task.subtasks.count, 1)))
                    .tint(theme.accentColor)
                    .padding(.bottom, 4)
                ForEach(task.sortedSubtasks) { sub in
                    TaskRowView(task: sub, showProject: false)
                }
            }
            InlineAddTask(defaults: ComposerDefaults(project: task.project, section: task.section, parent: task))
        }
    }

    private var comments: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Comments").font(theme.headlineFont)
            ForEach(task.comments.sorted { $0.createdAt < $1.createdAt }) { comment in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(theme.accentColor.gradient)
                        .frame(width: 26, height: 26)
                        .overlay(Image(systemName: "person.fill").font(.system(size: 12)).foregroundStyle(.white))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(comment.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(theme.smallFont)
                            .foregroundStyle(.secondary)
                        Text(LocalizedStringKey(comment.text))
                            .font(theme.bodyFont)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    Button {
                        withAnimation(.tidal) { context.delete(comment) }
                    } label: {
                        Image(systemName: "trash").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack {
                TextField("Comment", text: $newComment, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(theme.bodyFont)
                    .lineLimit(1...5)
                    .onSubmit(addComment)
                Button("Comment", action: addComment)
                    .buttonStyle(.glassProminent)
                    .tint(theme.accentColor)
                    .controlSize(.small)
                    .disabled(newComment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(10)
            .themedSurface(theme)
        }
    }

    private func addComment() {
        let text = newComment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        withAnimation(.tidal) { context.insert(TaskComment(text: text, task: task)) }
        newComment = ""
    }

    // MARK: Right column

    private var properties: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                property("Project") {
                    Menu {
                        ForEach(projects.filter { !$0.isArchived }) { project in
                            Button(project.name) { TaskOps.move(task, to: project, section: nil) }
                            ForEach(project.sortedSections) { section in
                                Button("    \(section.name)") { TaskOps.move(task, to: project, section: section) }
                            }
                        }
                    } label: {
                        if let project = task.project {
                            PillLabel(title: project.isInbox ? "Inbox" : project.name + (task.section.map { " / \($0.name)" } ?? ""),
                                      symbol: project.isInbox ? "tray" : "number",
                                      color: project.isInbox ? .secondary : project.color.color)
                        } else {
                            PillLabel(title: "Inbox", symbol: "tray")
                        }
                    }
                    .menuStyle(.button).buttonStyle(.plain).fixedSize()
                }
                .disabled(task.parent != nil)

                property("Date") {
                    VStack(alignment: .leading, spacing: 8) {
                        Menu {
                            DateMenuItems { TaskOps.schedule(task, $0) }
                        } label: {
                            if let due = task.dueDate {
                                PillLabel(title: DueFormatter.shared.label(for: due, hasTime: task.hasTime),
                                          symbol: task.recurrenceText == nil ? "calendar" : "arrow.triangle.2.circlepath",
                                          color: DateChip.style(for: due, hasTime: task.hasTime))
                            } else {
                                PillLabel(title: "No date", symbol: "calendar")
                            }
                        }
                        .menuStyle(.button).buttonStyle(.plain).fixedSize()

                        if task.dueDate != nil {
                            DatePicker("", selection: dueBinding, displayedComponents: .date)
                                .labelsHidden()
                                .datePickerStyle(.field)
                            Toggle("Time", isOn: hasTimeBinding).toggleStyle(.switch).controlSize(.mini)
                            if task.hasTime {
                                DatePicker("", selection: dueBinding, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                            }
                        }
                    }
                }

                property("Repeat") {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("e.g. every mon", text: $recurrenceDraft)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(commitRecurrence)
                        if !recurrenceDraft.isEmpty, RecurrenceRule(recurrenceDraft) == nil {
                            Text("Try “every day”, “every weekday”, “every 2 weeks”, “every 15th”")
                                .font(theme.smallFont).foregroundStyle(.secondary)
                        } else if let rule = task.recurrence {
                            Label(rule.text, systemImage: "arrow.triangle.2.circlepath")
                                .font(theme.smallFont).foregroundStyle(theme.accentColor)
                        }
                    }
                }

                property("Priority") {
                    Menu {
                        PriorityMenuItems { p in withAnimation(.tidal) { task.priority = p } }
                    } label: {
                        PillLabel(title: Priority.short(task.priority),
                                  symbol: task.priority == 4 ? "flag" : "flag.fill",
                                  color: Priority.color(task.priority))
                    }
                    .menuStyle(.button).buttonStyle(.plain).fixedSize()
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Created \(task.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    if let done = task.completedAt {
                        Text("Completed \(done.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
                .font(theme.smallFont)
                .foregroundStyle(.tertiary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.primary.opacity(0.025))
    }

    private func property<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(theme.smallFont).foregroundStyle(.secondary)
            content()
            Divider().opacity(0.4)
        }
    }

    private func commitRecurrence() {
        let text = recurrenceDraft.trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            task.recurrenceText = nil
        } else if let rule = RecurrenceRule(text) {
            task.recurrence = rule
            recurrenceDraft = rule.text
            if task.dueDate == nil {
                task.dueDate = rule.firstOccurrence(onOrAfter: .now, calendar: .current)
            }
        }
    }

    private var dueBinding: Binding<Date> {
        Binding(
            get: { task.dueDate ?? .now },
            set: { task.dueDate = task.hasTime ? $0 : Calendar.current.startOfDay(for: $0) }
        )
    }

    private var hasTimeBinding: Binding<Bool> {
        Binding(
            get: { task.hasTime },
            set: { on in
                guard let due = task.dueDate else { return }
                let cal = Calendar.current
                if on {
                    let hour = min(cal.component(.hour, from: .now) + 1, 23)
                    task.dueDate = cal.date(bySettingHour: hour, minute: 0, second: 0, of: due)
                } else {
                    task.dueDate = cal.startOfDay(for: due)
                }
                task.hasTime = on
            }
        )
    }
}
