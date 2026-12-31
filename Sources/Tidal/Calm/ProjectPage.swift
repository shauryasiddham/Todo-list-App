import SwiftData
import SwiftUI
import TidalCore

/// A project (or the Inbox), as a list or a board.
struct ProjectPage: View {
    @Bindable var project: Project

    @Environment(AppState.self) private var app
    @Environment(FoldStore.self) private var folds
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @Query private var tasks: [TaskItem]
    @State private var hovering = false

    init(project: Project) {
        self.project = project
        let id = project.persistentModelID
        _tasks = Query(
            filter: #Predicate<TaskItem> { $0.project?.persistentModelID == id && $0.parent == nil && !$0.isDone },
            sort: [SortDescriptor(\TaskItem.sortIndex)], animation: Motion.settle)
    }

    private var isBoard: Bool { project.viewMode == .board }

    var body: some View {
        let shown = tasks.filter(app.isVisible)
        let bySection = Dictionary(grouping: shown) { $0.section?.persistentModelID }
        let sections = project.sortedSections
        let loose = bySection[nil] ?? []

        Page(width: isBoard ? 1080 : nil) {
            header
            PageInput(placeholder: project.isInbox ? "Add a task" : "Add to \(project.name)", defaults: defaults,
                      focusTick: app.inlineComposerTick, onAdd: announce)
                .padding(.top, 24)
                .padding(.bottom, 4)
            if isBoard {
                board(sections, bySection)
            } else {
                list(sections, loose, bySection)
                if shown.isEmpty && sections.isEmpty {
                    EmptyNote(title: project.isInbox ? "Nothing waiting." : "Nothing here yet.",
                              message: project.isInbox ? "Tasks without a project land here." : "Type above to add the first one.")
                }
            }
        }
        .walks((hidesLoose(sections) && !isBoard ? [] : loose) + sections.filter { !$0.isCollapsed || isBoard }.flatMap { bySection[$0.persistentModelID] ?? [] }, in: app)
    }

    private var section: TaskSection? {
        app.composerSection.flatMap { id in project.sections.first { $0.persistentModelID == id } }
    }

    private var defaults: ComposerDefaults { ComposerDefaults(project: project, section: section) }

    private func announce(_ task: TaskItem) {
        guard task.project == project else { return app.say("Added to \(task.project?.name ?? "Inbox").") }
        // A new task should never land out of sight.
        if let section = task.section {
            if section.isCollapsed { withAnimation(.tidal) { section.isCollapsed = false } }
        } else {
            folds.open(looseKey)
        }
    }

    private var looseKey: String { "project.\(project.uuid.uuidString).none" }

    /// Tasks outside any section get a heading once there's something to tell them apart from.
    private func headsLoose(_ sections: [TaskSection]) -> Bool { !sections.isEmpty || p.design.sectionStyle != .none }
    private func hidesLoose(_ sections: [TaskSection]) -> Bool { headsLoose(sections) && folds.isClosed(looseKey) }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            PageTitle(project.isInbox ? "Inbox" : project.name)
            Spacer(minLength: 12)
            ProjectActions(project: project)
                .opacity(hovering ? 1 : 0.55)
            HStack(spacing: 10) {
                Button("List") { setMode(.list) }.buttonStyle(QuietButton(isOn: !isBoard))
                Button("Board") { setMode(.board) }.buttonStyle(QuietButton(isOn: isBoard))
            }
        }
        .font(p.body(14))
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .animation(Motion.standard, value: hovering)
    }

    private func setMode(_ mode: ViewMode) {
        withAnimation(.tidal) { project.viewMode = mode }
    }

    // MARK: List

    @ViewBuilder
    private func list(_ sections: [TaskSection], _ loose: [TaskItem], _ bySection: [PersistentIdentifier?: [TaskItem]]) -> some View {
        if !loose.isEmpty {
            let headed = headsLoose(sections)
            if headed {
                GroupHeading(title: sections.isEmpty ? "Tasks" : "No section", count: loose.count,
                             fold: folds.fold(looseKey, hiding: loose, in: app))
            } else {
                Color.clear.frame(height: 24)
            }
            if !hidesLoose(sections) { CardStack(tasks: loose, place: .project, inSection: headed) }
        }
        ForEach(sections) { section in
            SectionHeading(section: section, tasks: bySection[section.persistentModelID] ?? [])
            if !section.isCollapsed {
                CardStack(tasks: bySection[section.persistentModelID] ?? [], place: .project)
            }
        }
    }

    // MARK: Board

    private func board(_ sections: [TaskSection], _ bySection: [PersistentIdentifier?: [TaskItem]]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 18) {
                if sections.isEmpty || bySection[nil]?.isEmpty == false {
                    lane(nil, bySection[nil] ?? [])
                }
                ForEach(sections) { lane($0, bySection[$0.persistentModelID] ?? []) }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.automatic)
        .scrollClipDisabled()
    }

    private func lane(_ section: TaskSection?, _ tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let section {
                SectionHeading(section: section, tasks: tasks, collapses: false, isLane: true)
            } else {
                GroupHeading(title: "No section", count: tasks.count, isLane: true)
            }
            VStack(alignment: .leading, spacing: layout.cardSpacing) {
                ForEach(tasks) { BoardCard(task: $0).transition(.opacity) }
                Color.clear.frame(height: 44)
            }
            .padding(.horizontal, p.design.framesSections ? p.design.sectionPadding : 0)
            .modifier(SectionSlice(last: true))
        }
        .frame(width: layout.columnWidth, alignment: .top)
        .modifier(TaskDrop(radius: 16) { TaskOps.move($0, to: project, section: section, in: context) })
    }
}

/// The "⋯" menu for a project.
struct ProjectActions: View {
    let project: Project

    @Environment(\.palette) private var p

    var body: some View {
        Menu { ProjectMenuItems(project: project) } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(p.quiet)
                .frame(width: 26, height: 22)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Project options")
    }
}

struct ProjectMenuItems: View {
    let project: Project

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    var body: some View {
        Button("Add section") {
            let section = TaskSection(name: "New section", project: project)
            withAnimation(.tidal) { context.insert(section) }
            try? context.save()
            app.renamingSectionID = section.persistentModelID
        }
        if !project.isInbox {
            Button("Edit project…") { app.openProjectEditor(project) }
            Button("Add sub-project…") { app.openProjectEditor(parent: project) }
            Button(project.isFavorite ? "Unpin from top" : "Pin to top") {
                withAnimation(.tidal) { project.isFavorite.toggle() }
            }
            Divider()
            Button("Archive") {
                leave()
                withAnimation(.tidal) { project.isArchived = true }
                app.say("Archived. Find it under More.") { withAnimation(.tidal) { project.isArchived = false } }
            }
            Button("Delete project…", role: .destructive) { app.projectToDelete = project }
        }
    }

    private func leave() {
        if app.destination == .project(project.persistentModelID) { app.go(.today) }
    }
}

/// A section's name. Click it or its arrow to fold, double-click to rename.
struct SectionHeading: View {
    @Bindable var section: TaskSection
    let tasks: [TaskItem]
    var collapses = true
    /// A board column always continues below its heading.
    var isLane = false

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @FocusState private var naming: Bool
    @State private var hovering = false

    init(section: TaskSection, tasks: [TaskItem], collapses: Bool = true, isLane: Bool = false) {
        self.section = section
        self.tasks = tasks
        self.collapses = collapses
        self.isLane = isLane
    }

    private var count: Int { tasks.count }
    private var isClosed: Bool { collapses && section.isCollapsed && count > 0 }
    private var isRenaming: Bool { app.renamingSectionID == section.persistentModelID }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if collapses {
                // An empty section keeps the space, so every name lines up.
                FoldArrow(name: section.name, fold: Fold(isClosed: isClosed, toggle: fold))
                    .opacity(count > 0 ? 1 : 0)
                    .allowsHitTesting(count > 0)
                    .accessibilityHidden(count == 0)
            }
            if isRenaming {
                TextField("Section name", text: $section.name)
                    .textFieldStyle(.plain)
                    .font(p.body(13, .semibold))
                    .focused($naming)
                    .onSubmit(finishNaming)
                    .onExitCommand(perform: finishNaming)
                    .onAppear { naming = true }
                    .onChange(of: naming) { _, on in if !on { finishNaming() } }
            } else {
                Text(section.name)
                    .font(p.body(13, .semibold))
                    .foregroundStyle(p.text)
                    .onTapGesture(count: 2) { app.renamingSectionID = section.persistentModelID }
                    .onTapGesture { fold() }
                if isClosed { FoldedCount(count: count) }
            }
            Spacer(minLength: 4)
            HStack(spacing: 12) {
                Button("Add") {
                    app.composerSection = section.persistentModelID
                    app.inlineComposerTick += 1
                }
                .buttonStyle(QuietButton())
                Menu { items } label: {
                    Image(systemName: "ellipsis").foregroundStyle(p.quiet).frame(width: 20, height: 16).contentShape(.rect)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .fixedSize()
                .accessibilityLabel("Section options")
            }
            .font(p.body(13))
            .opacity(hovering ? 1 : 0)
            SectionCount(count: count)
        }
        .modifier(SectionTop(alone: !isLane && (count == 0 || isClosed)))
        .onHover { hovering = $0 }
        .animation(Motion.standard, value: hovering)
        .modifier(TaskDrop(action: drop))
        .contextMenu { items }
    }

    @ViewBuilder
    private var items: some View {
        Button("Rename") { app.renamingSectionID = section.persistentModelID }
        Divider()
        Button("Delete section, keep tasks", role: .destructive) { withAnimation(.tidal) { context.delete(section) } }
    }

    private func fold() {
        guard collapses, count > 0 else { return }
        if !section.isCollapsed { app.letGo(of: tasks) }
        withAnimation(.tidal) { section.isCollapsed.toggle() }
    }

    private func drop(_ ids: [String]) -> Bool {
        guard TaskOps.move(ids, to: section.project, section: section, in: context) else { return false }
        if collapses && section.isCollapsed { withAnimation(.tidal) { section.isCollapsed = false } }
        return true
    }

    private func finishNaming() {
        guard isRenaming else { return }
        if section.name.trimmingCharacters(in: .whitespaces).isEmpty { section.name = "Section" }
        app.renamingSectionID = nil
    }
}

struct BoardCard: View {
    let task: TaskItem

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @State private var hovering = false

    var body: some View {
        let id = task.persistentModelID
        let noticed = hovering || app.detailTaskID == id || app.selectedTaskID == id
        let checked = app.isChecked(task)

        HStack(alignment: .top, spacing: 11) {
            CheckCircle(checked: checked, tint: noticed ? p.priority(task.priority) : nil, size: layout.checkboxSize,
                        label: "Complete \(task.title)") { app.toggle(task, in: context) }
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title.isEmpty ? "Untitled" : task.title)
                    .font(p.body(layout.titleSize - 0.5))
                    .foregroundStyle(checked ? p.quiet : p.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let due = dueText {
                    Text(due.text).font(p.body(layout.metaSize)).foregroundStyle(due.late ? p.tintText : p.quiet)
                }
            }
            .padding(.top, 1)
            Spacer(minLength: 0)
        }
        .padding(layout.cardPadding)
        .modifier(CardSurface(hovering: hovering, selected: noticed && !hovering, radius: layout.cardRadius,
                              priority: checked ? 4 : task.priority))
        .opacity(checked ? 0.6 : 1)
        .contentShape(.rect)
        .onTapGesture { app.open(task) }
        .onHover { inside in
            withAnimation(Motion.standard) { hovering = inside }
            if inside { app.hoveredTaskID = id } else if app.hoveredTaskID == id { app.hoveredTaskID = nil }
        }
        .draggable(task.uuid.uuidString) { DragPreview(title: task.title) }
        .contextMenu { TaskContextMenu(task: task) }
        .accessibilityElement(children: .contain)
    }

    private var dueText: (text: String, late: Bool)? {
        guard let due = task.dueDate else { return nil }
        let f = DueFormatter.shared
        if let hint = f.hint(for: due, hasTime: task.hasTime, showsDay: true) { return (hint.text, hint.isLate) }
        return (f.dayLabel(for: due) + (task.hasTime ? ", \(f.timeLabel(for: due))" : ""), false)
    }
}
