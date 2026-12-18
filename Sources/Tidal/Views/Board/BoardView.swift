import SwiftData
import SwiftUI

/// Kanban board: each section is a column of glass cards. Drag cards between columns.
struct BoardView: View {
    let project: Project
    let tasks: [TaskItem]

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var newSectionName = ""
    @State private var addingSection = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenHeader(
                title: project.isInbox ? "Inbox" : project.name,
                symbol: project.isInbox ? "tray.fill" : "number",
                tint: project.isInbox ? Destination.inbox.tint : project.color.color
            ) {
                ProjectHeaderControls(project: project)
            }
            .padding(.horizontal, 28)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    BoardColumn(project: project, section: nil, title: "No section",
                                tasks: tasks.filter { $0.section == nil })
                    ForEach(project.sortedSections) { section in
                        BoardColumn(project: project, section: section, title: section.name,
                                    tasks: tasks.filter { $0.section == section })
                    }
                    addSectionColumn
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.visible)
        }
    }

    private var addSectionColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            if addingSection {
                TextField("Section name", text: $newSectionName)
                    .textFieldStyle(.plain)
                    .font(theme.headlineFont)
                    .onSubmit(addSection)
                    .padding(10)
                    .themedSurface(theme)
                HStack {
                    Button("Add section", action: addSection).buttonStyle(.glassProminent).tint(theme.accentColor)
                    Button("Cancel") { addingSection = false }.buttonStyle(.glass)
                }
                .controlSize(.small)
            } else {
                Button {
                    newSectionName = ""
                    withAnimation(.tidal) { addingSection = true }
                } label: {
                    Label("Add section", systemImage: "plus")
                        .font(theme.headlineFont)
                        .foregroundStyle(.secondary)
                        .frame(width: 272, alignment: .leading)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 272, alignment: .leading)
    }

    private func addSection() {
        let name = newSectionName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        withAnimation(.tidal) { context.insert(TaskSection(name: name, project: project)) }
        addingSection = false
    }
}

struct BoardColumn: View {
    let project: Project
    let section: TaskSection?
    let title: String
    let tasks: [TaskItem]

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(theme.headlineFont)
                Text("\(tasks.count)").font(theme.metaFont).foregroundStyle(.tertiary)
                Spacer()
                if let section {
                    Menu {
                        Button("Delete Section", role: .destructive) {
                            withAnimation(.tidal) { context.delete(section) }
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(.secondary)
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .buttonStyle(.plain)
                    .fixedSize()
                }
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVStack(spacing: CGFloat(layout.cardSpacing)) {
                    ForEach(tasks) { task in
                        TaskCard(task: task)
                    }
                    InlineAddTask(defaults: ComposerDefaults(project: project, section: section))
                }
                .padding(2)
            }
            .scrollIndicators(.never)
        }
        .padding(10)
        .frame(width: CGFloat(layout.columnWidth))
        .background {
            RoundedRectangle(cornerRadius: CGFloat(layout.panelRadius), style: .continuous)
                .fill(Color.primary.opacity(targeted ? 0.08 : 0.03))
        }
        .dropDestination(for: String.self) { ids, _ in
            return TaskOps.move(ids, to: project, section: section, in: context)
        } isTargeted: { inside in
            withAnimation(.tidal) { targeted = inside }
        }
    }
}

struct TaskCard: View {
    let task: TaskItem

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var hovering = false

    var body: some View {
        let checked = app.isChecked(task)

        HStack(alignment: .top, spacing: 10) {
            PriorityCheck(task: task)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(theme.sized(layout.titleSize))
                    .strikethrough(checked, color: .secondary)
                    .foregroundStyle(checked ? .secondary : .primary)
                    .lineLimit(4)
                if let line = task.notes.firstNonEmptyLine {
                    Text(line).font(theme.metaFont).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 8) {
                    if let due = task.dueDate {
                        DateChip(date: due, hasTime: task.hasTime, recurring: task.recurrenceText != nil)
                    }
                    if !task.subtasks.isEmpty {
                        Label("\(task.subtasks.count - task.openSubtaskCount)/\(task.subtasks.count)",
                              systemImage: "arrow.triangle.branch")
                            .font(theme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                    if !task.comments.isEmpty {
                        Label("\(task.comments.count)", systemImage: "text.bubble")
                            .font(theme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(CGFloat(layout.cardPadding))
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedSurface(theme, radius: CGFloat(layout.cardRadius), interactive: true, role: .card)
        .scaleEffect(hovering ? 1.015 : 1)
        .shadow(color: .black.opacity(hovering ? 0.12 : 0.04), radius: hovering ? 10 : 3, y: hovering ? 4 : 1)
        .opacity(checked && !task.isDone ? 0.55 : 1)
        .contentShape(.rect)
        .onHover { inside in
            withAnimation(.tidal) { hovering = inside }
            if inside { app.hoveredTaskID = task.persistentModelID }
        }
        .onTapGesture { app.detailTaskID = task.persistentModelID }
        .draggable(task.uuid.uuidString) {
            Text(task.title).font(theme.bodyFont).padding(10).themedSurface(theme)
        }
        .contextMenu { TaskContextMenu(task: task) }
    }
}
