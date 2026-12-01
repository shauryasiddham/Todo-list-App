import SwiftData
import SwiftUI

/// A project (or the Inbox) in List or Board view.
struct ProjectScreen: View {
    let project: Project

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var tasks: [TaskItem]

    init(project: Project) {
        self.project = project
        let id = project.persistentModelID
        _tasks = Query(
            filter: #Predicate<TaskItem> { $0.project?.persistentModelID == id && $0.parent == nil && !$0.isDone },
            sort: [SortDescriptor(\TaskItem.sortIndex)],
            animation: .tidal
        )
    }

    private var visibleTasks: [TaskItem] { tasks }

    var body: some View {
        Group {
            if project.viewMode == .board {
                BoardView(project: project, tasks: visibleTasks)
            } else {
                ScreenScroll {
                    header
                    listBody
                }
            }
        }
    }

    private var header: some View {
        ScreenHeader(
            title: project.isInbox ? "Inbox" : project.name,
            symbol: project.isInbox ? "tray.fill" : "number",
            tint: project.isInbox ? Destination.inbox.tint : project.color.color
        ) {
            ProjectHeaderControls(project: project)
        }
    }

    @ViewBuilder
    private var listBody: some View {
        let loose = visibleTasks.filter { $0.section == nil }
        ForEach(loose) { task in
            TaskRowView(task: task, showProject: false)
        }
        InlineAddTask(defaults: ComposerDefaults(project: project), listenToShortcut: true)

        AddSectionDivider(project: project)

        ForEach(project.sortedSections) { section in
            let sectionTasks = visibleTasks.filter { $0.section == section }
            SectionHeaderView(section: section, count: sectionTasks.count)
            if !section.isCollapsed {
                ForEach(sectionTasks) { task in
                    TaskRowView(task: task, showProject: false)
                }
                InlineAddTask(defaults: ComposerDefaults(project: project, section: section))
            }
            AddSectionDivider(project: project)
        }

        if visibleTasks.isEmpty && project.sections.isEmpty {
            EmptyListView(
                title: project.isInbox ? "Your inbox is clear" : "Nothing here yet",
                message: project.isInbox
                    ? "Tasks without a project land here. Press ⌘N or type “q” to add one."
                    : "Add a task, drag tasks onto this project, or start from a template (⇧⌘T).",
                symbol: project.isInbox ? "tray" : "sparkles"
            )
        }
    }
}

/// View switcher and "⋯" menu at the top right of a project.
struct ProjectHeaderControls: View {
    let project: Project

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            Picker("View", selection: Binding(
                get: { project.viewMode },
                set: { mode in withAnimation(.tidal) { project.viewMode = mode } }
            )) {
                ForEach(ViewMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("List or Board (⇧⌘B)")

            Menu {
                if !project.isInbox {
                    Button("Edit Project…") { app.openProjectEditor(project) }
                    Button(project.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                        withAnimation(.tidal) { project.isFavorite.toggle() }
                    }
                    Button("Add Sub-project…") { app.openProjectEditor(parent: project) }
                    Divider()
                }
                Menu("Theme") { ProjectThemeMenuItems(project: project) }
                Button("Add Section") {
                    withAnimation(.tidal) { context.insert(TaskSection(name: "New section", project: project)) }
                }
                if !project.isInbox {
                    Divider()
                    Button("Archive") {
                        withAnimation(.tidal) { project.isArchived = true }
                        app.destination = .inbox
                    }
                    Button("Delete Project", role: .destructive) {
                        app.destination = .inbox
                        withAnimation(.tidal) { context.delete(project) }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 26, height: 22)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .fixedSize()
        }
    }
}
