import SwiftData
import SwiftUI
import TidalCore

/// Reads the completion log with the user's goals.
struct KarmaReader {
    static func summary(_ logs: [CompletionLog]) -> KarmaSummary {
        KarmaCalculator(dailyGoal: Prefs.dailyGoalValue, weeklyGoal: Prefs.weeklyGoalValue, daysOff: Prefs.daysOffValue)
            .summarize(logs.map(\.date))
    }
}

/// Plain words on the page's own colour. Karma stays in view; everything else is one click away.
struct SidebarView: View {
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @Query(sort: \Project.sortIndex) private var projects: [Project]
    @AppStorage(Prefs.sidebarOrder) private var orderRaw = ""
    @AppStorage(Prefs.sidebarHidden) private var hiddenRaw = ""
    @AppStorage(Prefs.karmaEnabled) private var karmaEnabled = true
    @State private var showMore = false

    private static let calmOrder: [SidebarBlock] = [.today, .upcoming, .inbox, .favorites, .projects]

    var body: some View {
        let hidden = SidebarBlock.hidden(from: hiddenRaw)
        let order = (orderRaw.isEmpty ? Self.calmOrder : SidebarBlock.ordered(from: orderRaw)).filter { !hidden.contains($0) }

        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if karmaEnabled { KarmaSummaryButton().padding(.bottom, 16) }
                    ForEach(order) { block(for: $0) }
                    more.padding(.top, 18)
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)
            row("Settings", .settings).padding(10)
        }
        .padding(.top, p.design.sidebarStyle == .floating ? 38 : 46)
        .frame(width: layout.sidebarWidth)
        .modifier(SidebarSurface())
    }

    @ViewBuilder
    private func heading(_ title: String) -> some View {
        if p.design.sidebarHeadings {
            Text(title)
                .font(p.body(11.5, .semibold))
                .foregroundStyle(p.quiet)
                .padding(.leading, 9)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder
    private func block(for block: SidebarBlock) -> some View {
        switch block {
        case .today:
            row("Today", .today)
                .modifier(TaskDrop { TaskOps.reschedule($0, to: today, in: context) })
        case .upcoming:
            row("Upcoming", .upcoming)
                .modifier(TaskDrop { TaskOps.reschedule($0, to: QuickDates.tomorrow, in: context) })
        case .inbox:
            row("Inbox", .inbox)
                .modifier(TaskDrop { TaskOps.move($0, to: TidalStore.inbox(in: context), section: nil, in: context) })
        case .completed:
            row("Completed", .completed)
        case .favorites:
            let pinned = projects.filter { $0.isFavorite && !$0.isArchived && !$0.isInbox }
            if !pinned.isEmpty {
                Color.clear.frame(height: 18)
                heading("Pinned")
                ForEach(pinned) { ProjectRow(project: $0, depth: 0, showsChildren: false) }
            }
        case .projects:
            let roots = projects.filter { $0.parent == nil && !$0.isInbox && !$0.isArchived && !$0.isFavorite }
            Color.clear.frame(height: 18)
            heading("Projects")
            ForEach(roots) { ProjectRow(project: $0, depth: 0, showsChildren: true) }
            if projects.allSatisfy({ $0.isInbox || $0.isArchived }) {
                SidebarRow(title: "New project", symbol: "plus", selected: false) { app.openProjectEditor() }
            }
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 1) {
            SidebarRow(title: showMore ? "Less" : "More", symbol: "ellipsis", selected: false) {
                withAnimation(.tidal) { showMore.toggle() }
            }
            if showMore {
                VStack(alignment: .leading, spacing: 1) {
                    SidebarRow(title: "Search", symbol: "magnifyingglass", selected: false) { app.showSearch = true }
                    SidebarRow(title: "New project", symbol: "plus", selected: false) { app.openProjectEditor() }
                    SidebarRow(title: "Templates", symbol: "square.on.square", selected: false) { app.showTemplates = true }
                    row("Completed", .completed)
                    row("Archive", .archived)
                }
                .transition(.opacity)
            }
        }
    }

    private func row(_ title: String, _ destination: Destination) -> some View {
        SidebarRow(title: title, symbol: destination.outline, selected: app.destination == destination) { app.go(destination) }
    }
}

/// Plain, a tinted panel with an edge, or a floating card.
struct SidebarSurface: ViewModifier {
    @Environment(\.palette) private var p

    func body(content: Content) -> some View {
        let d = p.design
        switch d.sidebarStyle {
        case .plain, .panel:
            content
                .background(p.sidebarFill)
                .overlay(alignment: .trailing) {
                    if d.sidebarDivider { Rectangle().fill(p.edge).frame(width: 1) }
                }
        case .floating:
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            content
                .background { shape.fill(p.sidebarFill) }
                .overlay { shape.strokeBorder(p.edge).opacity(d.sidebarDivider ? 1 : 0) }
                .padding(8)
        }
    }
}

struct SidebarRow: View {
    let title: String
    var symbol: String?
    var dot: Color?
    let selected: Bool
    var depth = 0
    let action: () -> Void

    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                mark
                Text(title)
                    .font(p.body(layout.sidebarTextSize, selected ? .semibold : .regular))
                    .foregroundStyle(selected || hovering ? p.text : p.quiet)
                    .lineLimit(1)
            }
                .padding(.leading, 9 + CGFloat(depth) * 13)
                .padding(.trailing, 9)
                .padding(.vertical, layout.sidebarRowPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(background))
                .overlay(alignment: .leading) {
                    if selected && p.design.sidebarHighlight == .bar {
                        Capsule().fill(p.tint).frame(width: 3).padding(.vertical, 5)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var background: Color {
        if selected && p.design.sidebarHighlight == .fill { return p.tint.opacity(p.sidebarSelected) }
        return hovering ? p.wash : .clear
    }

    @ViewBuilder
    private var mark: some View {
        let width = layout.sidebarIconSize + 5
        if let dot {
            if p.design.sidebarDots {
                Circle().fill(dot).frame(width: 9, height: 9).frame(width: width)
            }
        } else if let symbol, p.design.sidebarIcons {
            Image(systemName: symbol)
                .font(.system(size: layout.sidebarIconSize))
                .foregroundStyle(selected ? p.tintText : p.quiet)
                .frame(width: width)
        }
    }
}

/// A project: drop tasks in, drag to reorder, hold ⌥ while dropping another project to nest it.
struct ProjectRow: View {
    let project: Project
    let depth: Int
    let showsChildren: Bool

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    var body: some View {
        let id = project.persistentModelID
        VStack(alignment: .leading, spacing: 1) {
            SidebarRow(title: project.name, dot: project.color.color, selected: app.destination == .project(id), depth: depth) { app.go(.project(id)) }
                .draggable("project:" + project.uuid.uuidString) { DragPreview(title: project.name) }
                .modifier(TaskDrop(action: drop))
                .contextMenu { ProjectMenuItems(project: project) }
            if showsChildren {
                ForEach(project.sortedChildren) { ProjectRow(project: $0, depth: depth + 1, showsChildren: true) }
            }
        }
    }

    private func drop(_ items: [String]) -> Bool {
        let ids = items.filter { $0.hasPrefix("project:") }.compactMap { UUID(uuidString: String($0.dropFirst(8))) }
        guard !ids.isEmpty else { return TaskOps.move(items, to: project, section: nil, in: context) }
        let found = (try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { ids.contains($0.uuid) }))) ?? []
        let dragged = found.filter { $0 != project && !isAncestor($0) }
        guard !dragged.isEmpty else { return false }
        let nest = NSEvent.modifierFlags.contains(.option)
        withAnimation(.tidal) {
            for (offset, item) in dragged.enumerated() {
                item.parent = nest ? project : project.parent
                item.sortIndex = nest ? Date.now.timeIntervalSinceReferenceDate + Double(offset)
                    : project.sortIndex - 0.001 * Double(dragged.count - offset)
            }
        }
        return true
    }

    private func isAncestor(_ candidate: Project) -> Bool {
        var current = project.parent
        while let node = current {
            if node == candidate { return true }
            current = node.parent
        }
        return false
    }
}

/// Streak, karma and today's progress. Click for the full picture.
struct KarmaSummaryButton: View {
    @Environment(AppState.self) private var app
    @Environment(\.palette) private var p
    @Query private var logs: [CompletionLog]
    @AppStorage(Prefs.dailyGoal) private var goal = 5
    @State private var hovering = false

    var body: some View {
        let s = KarmaReader.summary(logs)
        let progress = min(Double(s.todayCount) / Double(max(goal, 1)), 1)
        Button { app.go(.progress) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Heading(s.currentStreak == 1 ? "1 day" : "\(s.currentStreak) days", size: 18)
                Text("\(s.points.formatted()) karma")
                    .font(p.body(13))
                    .foregroundStyle(p.quiet)
                    .contentTransition(.numericText())
                Capsule()
                    .fill(p.strongWash)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in Capsule().fill(p.tint).frame(width: g.size.width * progress) }
                    }
                    .frame(height: 3)
                    .padding(.top, 7)
            }
            .padding(9)
            .background(RoundedRectangle(cornerRadius: 10).fill(hovering || app.destination == .progress ? p.wash : .clear))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.tidal, value: s.points)
        .animation(Motion.quick, value: hovering)
        .accessibilityLabel("\(s.currentStreak) day streak, \(s.points) karma, \(s.todayCount) of \(goal) done today")
    }
}

struct ProgressPage: View {
    @Environment(\.palette) private var p
    @Query private var logs: [CompletionLog]
    @AppStorage(Prefs.dailyGoal) private var goal = 5

    var body: some View {
        let s = KarmaReader.summary(logs)
        let left = max(goal - s.todayCount, 0)

        Page {
            PageTitle(s.currentStreak == 1 ? "1 day in a row" : "\(s.currentStreak) days in a row")
            Text(left == 0 ? "Today’s goal is done." : "\(left) more today keeps it going.")
                .font(p.body(14))
                .foregroundStyle(p.quiet)
                .padding(.top, 6)
            bars(s.last7Days).padding(.top, 34)
            HStack(alignment: .top, spacing: 44) {
                figure(s.points.formatted(), "karma")
                figure(s.level.name, s.level.next.map { "\(($0.threshold - s.points).formatted()) to \($0.name)" } ?? "Top level")
                figure("\(s.longestStreak)", "longest streak")
                figure("\(s.weekCount)", "of \(s.weeklyGoal) this week")
            }
            .padding(.top, 34)
        }
    }

    private func bars(_ days: [Int]) -> some View {
        let top = Double(max(days.max() ?? 0, goal, 1))
        return HStack(alignment: .bottom, spacing: 14) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, count in
                let day = Calendar.current.date(byAdding: .day, value: i - 6, to: .now) ?? .now
                VStack(spacing: 6) {
                    Text("\(count)")
                    RoundedRectangle(cornerRadius: 7)
                        .fill(i == 6 ? p.tint : p.strongWash)
                        .frame(height: max(4, 108 * Double(count) / top))
                    Text(i == 6 ? "Today" : day.formatted(.dateTime.weekday(.abbreviated)))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue("\(count) done")
            }
        }
        .font(p.body(12.5))
        .foregroundStyle(p.quiet)
        .frame(height: 160, alignment: .bottom)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Heading(value, size: 28)
            Text(label).font(p.body(13)).foregroundStyle(p.quiet)
        }
    }
}
