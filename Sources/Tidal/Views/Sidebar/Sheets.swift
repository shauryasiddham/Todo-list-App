import SwiftData
import SwiftUI

/// Create or edit a project: name, colour, parent, favourite, default view.
struct ProjectEditor: View {
    let project: Project?
    let parent: Project?
    let onDone: (Project?) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query(sort: \Project.sortIndex) private var projects: [Project]

    @State private var name = ""
    @State private var color: ProjectColor = .blue
    @State private var parentID: PersistentIdentifier?
    @State private var favorite = false
    @State private var viewMode: ViewMode = .list
    @State private var themeKey = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(project == nil ? "Add project" : "Edit project").font(theme.scaled(18, .bold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(theme.smallFont).foregroundStyle(.secondary)
                TextField("Project name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(save)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Colour").font(theme.smallFont).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 8), count: 8), spacing: 8) {
                    ForEach(ProjectColor.allCases) { c in
                        Circle()
                            .fill(c.color.gradient)
                            .frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(color == c ? 0.9 : 0), lineWidth: 2).padding(-3))
                            .scaleEffect(color == c ? 1.1 : 1)
                            .onTapGesture { withAnimation(.tidalPop) { color = c } }
                            .help(c.title)
                    }
                }
            }

            Picker("Parent project", selection: $parentID) {
                Text("No parent").tag(PersistentIdentifier?.none)
                ForEach(projects.filter { !$0.isInbox && !$0.isArchived && $0 != project }) { p in
                    Text(p.name).tag(PersistentIdentifier?.some(p.persistentModelID))
                }
            }

            Picker("View", selection: $viewMode) {
                ForEach(ViewMode.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                Text("Theme").font(theme.smallFont).foregroundStyle(.secondary)
                ProjectThemePicker(themeKey: $themeKey, color: color)
            }

            Toggle("Add to favorites", isOn: $favorite)

            HStack {
                Spacer()
                Button("Cancel") { onDone(nil) }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                Button(project == nil ? "Add" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.glassProminent)
                    .tint(theme.accentColor)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 440)
        .onAppear {
            if let project {
                name = project.name
                color = project.color
                parentID = project.parent?.persistentModelID
                favorite = project.isFavorite
                viewMode = project.viewMode
                themeKey = project.themeKey
            } else {
                color = .next(after: projects.count)
                parentID = parent?.persistentModelID
                viewMode = Prefs.defaultViewMode
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let newParent = parentID.flatMap { context.model(for: $0) as? Project }
        let target: Project
        if let project {
            target = project
        } else {
            target = Project(name: trimmed, color: color, parent: newParent)
            context.insert(target)
        }
        target.name = trimmed
        target.colorKey = color.rawValue
        target.parent = newParent
        target.isFavorite = favorite
        target.viewMode = viewMode
        target.themeKey = themeKey
        try? context.save()
        onDone(target)
    }
}

/// ⌘K: jump to a project or task by typing.
struct SearchPalette: View {
    let onClose: () -> Void

    @Environment(AppState.self) private var app
    @Environment(\.theme) private var theme
    @Query(sort: \Project.sortIndex) private var projects: [Project]
    @Query(filter: #Predicate<TaskItem> { !$0.isDone }, sort: \TaskItem.sortIndex) private var tasks: [TaskItem]
    @State private var query = ""
    @FocusState private var focused: Bool

    private enum Hit: Identifiable {
        case destination(Destination, String, String)
        case project(Project)
        case task(TaskItem)

        var id: String {
            switch self {
            case .destination(_, let title, _): "d-\(title)"
            case .project(let p): "p-\(p.uuid)"
            case .task(let t): "t-\(t.uuid)"
            }
        }
    }

    private var hits: [Hit] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let nav: [Hit] = [
            .destination(.inbox, "Inbox", "tray.fill"),
            .destination(.today, "Today", "calendar.circle.fill"),
            .destination(.upcoming, "Upcoming", "calendar"),
            .destination(.completed, "Completed", "checkmark.circle.fill"),
        ]
        guard !q.isEmpty else { return nav + projects.filter { !$0.isInbox && !$0.isArchived }.prefix(6).map(Hit.project) }
        let navHits = nav.filter {
            if case .destination(_, let title, _) = $0 { return title.lowercased().contains(q) }
            return false
        }
        let projectHits = projects.filter { !$0.isArchived && $0.name.lowercased().contains(q) }.map(Hit.project)
        let taskHits = tasks.filter { $0.title.lowercased().contains(q) || $0.notes.lowercased().contains(q) }
            .prefix(30).map(Hit.task)
        return navHits + projectHits + taskHits
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search tasks and projects", text: $query)
                    .textFieldStyle(.plain)
                    .font(theme.scaled(17))
                    .focused($focused)
                    .onSubmit { if let first = hits.first { open(first) } }
                    .onExitCommand(perform: onClose)
            }
            .padding(16)
            Divider().opacity(0.5)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(hits) { hit in
                        Button { open(hit) } label: { row(hit) }
                            .buttonStyle(.plain)
                    }
                    if hits.isEmpty {
                        Text("No results").font(theme.metaFont).foregroundStyle(.secondary).padding(16)
                    }
                }
                .padding(8)
            }
            .frame(height: 340)
        }
        .frame(width: 560)
        .onAppear { focused = true }
    }

    @ViewBuilder
    private func row(_ hit: Hit) -> some View {
        HStack(spacing: 10) {
            switch hit {
            case .destination(let d, let title, let symbol):
                Image(systemName: symbol).foregroundStyle(d.tint).frame(width: 20)
                Text(title).font(theme.bodyFont)
            case .project(let p):
                ProjectDot(color: p.color.color).frame(width: 20)
                Text(p.name).font(theme.bodyFont)
            case .task(let t):
                Circle().strokeBorder(Priority.color(t.priority), lineWidth: 1.5).frame(width: 14, height: 14).frame(width: 20)
                Text(t.title).font(theme.bodyFont).lineLimit(1)
                Spacer()
                if let p = t.project {
                    Text(p.isInbox ? "Inbox" : p.name).font(theme.metaFont).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(.rect)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.0001)))
    }

    private func open(_ hit: Hit) {
        switch hit {
        case .destination(let d, _, _): app.destination = d
        case .project(let p): app.destination = .project(p.persistentModelID)
        case .task(let t): app.detailTaskID = t.persistentModelID
        }
        onClose()
    }
}

/// The floating quick-add window (⌘N / Q).
struct QuickAddSheet: View {
    let defaults: ComposerDefaults
    let onClose: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick add").font(theme.headlineFont).foregroundStyle(.secondary)
            TaskComposer(defaults: defaults, focusTick: 1, onClose: onClose)
            Text("Tip: “Pay rent every 1st #Home p1”, “Standup every weekday 9am”, “Gym tomorrow 7am /Morning”")
                .font(theme.smallFont)
                .foregroundStyle(.tertiary)
        }
        .padding(18)
        .frame(width: 640)
    }
}
