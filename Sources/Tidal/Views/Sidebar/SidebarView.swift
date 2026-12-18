import AppKit
import SwiftData
import SwiftUI
import TidalCore

struct SidebarView: View {
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(filter: #Predicate<TaskItem> { !$0.isDone && $0.parent == nil }) private var openTasks: [TaskItem]
    @Query(sort: \Project.sortIndex) private var projects: [Project]
    @AppStorage(Prefs.sidebarOrder) private var orderRaw = ""
    @AppStorage(Prefs.sidebarHidden) private var hiddenRaw = ""
    @AppStorage(Prefs.karmaEnabled) private var karmaEnabled = true
    @State private var projectsExpanded = true

    var body: some View {
        let counts = Counts(tasks: openTasks, today: today)
        let hidden = SidebarBlock.hidden(from: hiddenRaw)

        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                topBar
                addTaskButton
                    .padding(.bottom, 6)

                ForEach(SidebarBlock.ordered(from: orderRaw).filter { !hidden.contains($0) }) { block in
                    blockView(block, counts: counts)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.never)
        .background {
            if theme.isCrisp {
                theme.surfaceFill(.sidebar)
                    .ignoresSafeArea()
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(theme.hairline).frame(width: 1).ignoresSafeArea()
                    }
            }
        }
    }

    // MARK: Top

    private var topBar: some View {
        HStack(spacing: 8) {
            if karmaEnabled {
                KarmaChip()
            } else {
                Text("Tidal").font(theme.headlineFont)
            }
            Spacer()
            Button { app.showSearch = true } label: {
                Image(systemName: "magnifyingglass").frame(width: 26, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Search (⌘K)")
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 8)
    }

    private var addTaskButton: some View {
        Button { app.showQuickAdd = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, theme.accentColor)
                Text("Add task")
                    .font(theme.headlineFont)
                    .foregroundStyle(theme.accentColor)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Quick add (⌘N or Q)")
    }

    // MARK: Blocks

    @ViewBuilder
    private func blockView(_ block: SidebarBlock, counts: Counts) -> some View {
        switch block {
        case .inbox:
            NavRow(title: "Inbox", symbol: "tray.fill", tint: Destination.inbox.tint,
                   count: counts.inbox, selected: app.destination == .inbox) { app.destination = .inbox }
                .modifier(TaskDropTarget { ids in
                    TaskOps.move(ids, to: TidalStore.inbox(in: context), section: nil, in: context)
                })
        case .today:
            NavRow(title: "Today", symbol: "calendar.circle.fill", tint: Destination.today.tint,
                   count: counts.today, badgeColor: counts.overdue > 0 ? .red : nil,
                   selected: app.destination == .today) { app.destination = .today }
                .modifier(TaskDropTarget { ids in TaskOps.reschedule(ids, to: today, in: context) })
        case .upcoming:
            NavRow(title: "Upcoming", symbol: "calendar", tint: Destination.upcoming.tint,
                   count: 0, selected: app.destination == .upcoming) { app.destination = .upcoming }
                .modifier(TaskDropTarget { ids in
                    TaskOps.reschedule(ids, to: QuickDates.tomorrow, in: context)
                })
        case .completed:
            NavRow(title: "Completed", symbol: "checkmark.circle.fill", tint: Destination.completed.tint,
                   count: 0, selected: app.destination == .completed) { app.destination = .completed }
        case .favorites:
            let favorites = projects.filter { $0.isFavorite && !$0.isArchived && !$0.isInbox }
            if !favorites.isEmpty {
                SidebarHeading(title: "Favorites")
                ForEach(favorites) { project in
                    ProjectRow(project: project, depth: 0, count: counts.byProject[project.persistentModelID] ?? 0,
                               counts: counts, showChildren: false)
                }
            }
        case .projects:
            HStack {
                SidebarHeading(title: "My Projects")
                Spacer()
                Menu {
                    Button("New Project…") { app.openProjectEditor() }
                    Button("From Template…") { app.showTemplates = true }
                } label: {
                    Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .fixedSize()
                .foregroundStyle(.secondary)
                .help("Add project")
                Button {
                    withAnimation(.tidal) { projectsExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .rotationEffect(.degrees(projectsExpanded ? 90 : 0))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.trailing, 8)

            if projectsExpanded {
                let roots = projects.filter { $0.parent == nil && !$0.isInbox && !$0.isArchived }
                ForEach(roots) { project in
                    ProjectRow(project: project, depth: 0, count: counts.byProject[project.persistentModelID] ?? 0,
                               counts: counts, showChildren: true)
                }
                if roots.isEmpty {
                    Button { app.showTemplates = true } label: {
                        Label("Start from a template", systemImage: "square.grid.2x2")
                            .font(theme.metaFont)
                            .foregroundStyle(theme.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    Button { app.openProjectEditor() } label: {
                        Label("Add a project", systemImage: "plus")
                            .font(theme.metaFont)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Open-task counts for the sidebar, computed in one pass.
struct Counts {
    var inbox = 0
    var today = 0
    var overdue = 0
    var byProject: [PersistentIdentifier: Int] = [:]

    init(tasks: [TaskItem], today startOfToday: Date) {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        for task in tasks {
            if let due = task.dueDate, due < tomorrow {
                today += 1
                if due < startOfToday { overdue += 1 }
            }
            if let project = task.project {
                if project.isInbox { inbox += 1 }
                byProject[project.persistentModelID, default: 0] += 1
            }
        }
    }
}

struct SidebarHeading: View {
    let title: String
    @Environment(\.theme) private var theme

    var body: some View {
        Text(title)
            .font(theme.smallFont.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 16)
            .padding(.bottom, 4)
    }
}

struct NavRow: View {
    let title: String
    let symbol: String
    let tint: Color
    let count: Int
    var badgeColor: Color?
    let selected: Bool
    let action: () -> Void

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(theme.sized(layout.sidebarIconSize, .medium))
                    .foregroundStyle(tint)
                    .frame(width: CGFloat(layout.sidebarIconSize + 6))
                Text(title)
                    .font(theme.sized(layout.sidebarTextSize))
                    .foregroundStyle(selected ? theme.accentColor : .primary)
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(theme.metaFont)
                        .foregroundStyle(badgeColor ?? .secondary)
                        .contentTransition(.numericText())
                        .animation(.tidal, value: count)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, CGFloat(layout.sidebarRowPadding))
            .background {
                RoundedRectangle(cornerRadius: theme.cornerRadius * 0.7, style: .continuous)
                    .fill(selected ? theme.accentColor.opacity(0.14) : Color.primary.opacity(hovering ? 0.05 : 0))
            }
            .overlay(alignment: .leading) { CrispSelectionBar(visible: selected) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A project in the sidebar tree: drag to reorder or nest, drop tasks onto it, right-click to manage.
struct ProjectRow: View {
    let project: Project
    let depth: Int
    let count: Int
    let counts: Counts
    let showChildren: Bool

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var hovering = false
    @State private var targeted = false

    var body: some View {
        let selected = app.destination == .project(project.persistentModelID)
        let children = project.sortedChildren

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                if showChildren && !children.isEmpty {
                    Button {
                        withAnimation(.tidal) { project.isExpanded.toggle() }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(project.isExpanded ? 90 : 0))
                            .foregroundStyle(.tertiary)
                            .frame(width: 10)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 10, height: 1)
                }
                ProjectDot(color: project.color.color, size: CGFloat(layout.sidebarIconSize * 0.95 * theme.textScale))
                Text(project.name)
                    .font(theme.sized(layout.sidebarTextSize))
                    .foregroundStyle(selected ? theme.accentColor : .primary)
                    .lineLimit(1)
                Spacer()
                if count > 0 {
                    Text("\(count)").font(theme.metaFont).foregroundStyle(.secondary)
                }
            }
            .padding(.leading, 2 + CGFloat(depth) * 16)
            .padding(.trailing, 10)
            .padding(.vertical, CGFloat(layout.sidebarRowPadding))
            .background {
                RoundedRectangle(cornerRadius: theme.cornerRadius * 0.7, style: .continuous)
                    .fill(rowFill(selected: selected))
            }
            .overlay(alignment: .leading) { CrispSelectionBar(visible: selected) }
            .contentShape(.rect)
            .onTapGesture { app.destination = .project(project.persistentModelID) }
            .onHover { hovering = $0 }
            .draggable("project:" + project.uuid.uuidString)
            .dropDestination(for: String.self) { items, _ in
                return handleDrop(items)
            } isTargeted: { targeted = $0 }
            .contextMenu {
                Button("Edit Project…") { app.openProjectEditor(project) }
                Button("Add Sub-project…") { app.openProjectEditor(parent: project) }
                Button(project.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                    withAnimation(.tidal) { project.isFavorite.toggle() }
                }
                Menu("View As") {
                    ForEach(ViewMode.allCases) { mode in
                        Button(mode.title) { project.viewMode = mode }
                    }
                }
                Menu("Theme") { ProjectThemeMenuItems(project: project) }
                if project.parent != nil {
                    Button("Move to Top Level") { withAnimation(.tidal) { project.parent = nil } }
                }
                Divider()
                Button("Archive") {
                    if selected { app.destination = .inbox }
                    withAnimation(.tidal) { project.isArchived = true }
                }
                Button("Delete Project", role: .destructive) {
                    if selected { app.destination = .inbox }
                    withAnimation(.tidal) { context.delete(project) }
                }
            }

            if showChildren && project.isExpanded {
                ForEach(children) { child in
                    ProjectRow(project: child, depth: depth + 1,
                               count: counts.byProject[child.persistentModelID] ?? 0,
                               counts: counts, showChildren: true)
                }
            }
        }
    }

    private func rowFill(selected: Bool) -> Color {
        if selected { return theme.accentColor.opacity(0.14) }
        if targeted { return theme.accentColor.opacity(0.2) }
        return Color.primary.opacity(hovering ? 0.05 : 0)
    }

    /// Tasks dropped here move into the project. A project dropped here is placed just above it
    /// (same parent), or nested inside it when ⌥ is held.
    private func handleDrop(_ items: [String]) -> Bool {
        let projectIDs = items.filter { $0.hasPrefix("project:") }.compactMap { UUID(uuidString: String($0.dropFirst(8))) }
        if !projectIDs.isEmpty {
            let descriptor = FetchDescriptor<Project>(predicate: #Predicate { projectIDs.contains($0.uuid) })
            let dragged = ((try? context.fetch(descriptor)) ?? []).filter { $0 != project && !isAncestor($0, of: project) }
            guard !dragged.isEmpty else { return false }
            let nest = NSEvent.modifierFlags.contains(.option)
            withAnimation(.tidal) {
                for (offset, p) in dragged.enumerated() {
                    if nest {
                        p.parent = project
                        project.isExpanded = true
                        p.sortIndex = Date.now.timeIntervalSinceReferenceDate + Double(offset)
                    } else {
                        p.parent = project.parent
                        p.sortIndex = project.sortIndex - 0.001 * Double(dragged.count - offset)
                    }
                }
            }
            return true
        }
        return TaskOps.move(items, to: project, section: nil, in: context)
    }

    private func isAncestor(_ candidate: Project, of node: Project) -> Bool {
        var current = node.parent
        while let p = current {
            if p == candidate { return true }
            current = p.parent
        }
        return false
    }
}

/// Generic "drop tasks here" highlight for sidebar rows.
struct TaskDropTarget: ViewModifier {
    let action: ([String]) -> Bool
    @Environment(\.theme) private var theme
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: theme.cornerRadius * 0.7, style: .continuous)
                    .fill(theme.accentColor.opacity(targeted ? 0.22 : 0))
            }
            .dropDestination(for: String.self) { items, _ in
                return action(items.filter { !$0.hasPrefix("project:") })
            } isTargeted: { targeted = $0 }
    }
}

/// In Crisp themes, the selected sidebar row gets a solid accent bar on its left edge.
struct CrispSelectionBar: View {
    let visible: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        if theme.isCrisp && visible {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(theme.accentColor)
                .frame(width: 3)
                .padding(.vertical, 5)
                .transition(.opacity)
        }
    }
}
