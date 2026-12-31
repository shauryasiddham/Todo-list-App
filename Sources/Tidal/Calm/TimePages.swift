import SwiftData
import SwiftUI
import TidalCore

struct TodayPage: View {
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(FoldStore.self) private var folds
    @Environment(\.palette) private var p
    @Query private var tasks: [TaskItem]
    @Query private var soon: [TaskItem]

    init(today: Date) {
        self.today = today
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let far = Date.distantFuture
        _tasks = Query(
            filter: #Predicate<TaskItem> { !$0.isDone && $0.parent == nil && ($0.dueDate ?? far) < tomorrow },
            sort: [SortDescriptor(\TaskItem.sortIndex)], animation: Motion.settle)
        _soon = Query(filter: #Predicate<TaskItem> {
            !$0.isDone && $0.parent == nil && ($0.dueDate ?? far) >= tomorrow && ($0.dueDate ?? far) < nextWeek
        })
    }

    var body: some View {
        let shown = tasks.filter(app.isVisible)
        let earlier = shown.filter { ($0.dueDate ?? today) < today }
            .sorted { ($0.dueDate ?? today, $0.sortIndex) < ($1.dueDate ?? today, $1.sortIndex) }
        let now = shown.filter { ($0.dueDate ?? today) >= today }
        let later = soon.filter(app.isVisible).count
        // A list with nothing to tell it apart from needs no heading, so it can't be closed either.
        let headed = !earlier.isEmpty || p.design.sectionStyle != .none
        let hidesEarlier = folds.isClosed(Self.earlierKey), hidesNow = headed && folds.isClosed(Self.todayKey)

        Page {
            TimelineView(.everyMinute) { context in
                PageTitle(Self.greeting(at: context.date))
            }
            PageInput(placeholder: "What needs doing?", defaults: ComposerDefaults(dueDate: today),
                      focusTick: app.inlineComposerTick, onAdd: announce)
                .padding(.top, 24)
                .padding(.bottom, 4)

            if !earlier.isEmpty {
                earlierHeading(earlier)
                if !hidesEarlier { CardStack(tasks: earlier, place: .today) }
            }
            if !now.isEmpty {
                if headed {
                    GroupHeading(title: "Today", count: now.count, fold: folds.fold(Self.todayKey, hiding: now, in: app))
                } else {
                    Color.clear.frame(height: 24)
                }
                if !hidesNow { CardStack(tasks: now, place: .today, inSection: headed) }
            }
            if shown.isEmpty {
                EmptyNote(title: "That’s everything for today.", message: "Tomorrow’s tasks are in Upcoming.")
            }
            if later > 0 {
                Button("\(later) more this week") { app.go(.upcoming) }
                    .buttonStyle(QuietButton())
                    .font(p.body(14))
                    .padding(.top, 20)
            }
        }
        .walks((hidesEarlier ? [] : earlier) + (hidesNow ? [] : now), in: app)
    }

    private static let earlierKey = "today.earlier", todayKey = "today.today"

    private func earlierHeading(_ tasks: [TaskItem]) -> some View {
        GroupHeading(title: "Earlier", count: tasks.count, fold: folds.fold(Self.earlierKey, hiding: tasks, in: app)) {
            Button("Move to today") { moveToToday(tasks) }
                .buttonStyle(QuietButton())
                .font(p.body(13))
                .fixedSize()
        }
    }

    private func moveToToday(_ tasks: [TaskItem]) {
        let before = tasks.map { ($0, $0.dueDate) }
        folds.open(Self.todayKey)
        for task in tasks { TaskOps.schedule(task, today) }
        app.say("Moved to today.") {
            withAnimation(.tidal) { for (task, date) in before { task.dueDate = date } }
        }
    }

    private func announce(_ task: TaskItem) {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        if let due = task.dueDate, due < tomorrow {
            folds.open(due < today ? Self.earlierKey : Self.todayKey)
            return
        }
        app.say("Added to \(task.dueDate.map { DueFormatter.shared.dayLabel(for: $0) } ?? task.project?.name ?? "Inbox").")
    }

    static func greeting(at date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case ..<5: "Still up?"
        case ..<12: "Good morning"
        case ..<18: "Good afternoon"
        default: "Good evening"
        }
    }
}

struct UpcomingPage: View {
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(FoldStore.self) private var folds
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Query private var tasks: [TaskItem]
    @State private var weekOffset = 0
    @State private var hoveringWeek = false

    init(today: Date) {
        self.today = today
        let past = Date.distantPast
        _tasks = Query(
            filter: #Predicate<TaskItem> { !$0.isDone && $0.parent == nil && ($0.dueDate ?? past) > past },
            sort: [SortDescriptor(\TaskItem.dueDate), SortDescriptor(\TaskItem.sortIndex)], animation: Motion.settle)
    }

    var body: some View {
        let calendar = Calendar.current
        let shown = tasks.filter(app.isVisible)
        let earlier = shown.filter { ($0.dueDate ?? today) < today }
        let ahead = shown.filter { ($0.dueDate ?? today) >= today }
        let days = Dictionary(grouping: ahead) { calendar.startOfDay(for: $0.dueDate ?? today) }
        let order = days.keys.sorted()
        let closed = Set(order.filter { folds.isClosed(Self.key($0)) })
        let hidesEarlier = folds.isClosed(Self.earlierKey)

        ScrollViewReader { proxy in
            Page {
                PageTitle("Upcoming")
                week(busy: Set(order), proxy: proxy).padding(.top, 20)
                PageInput(placeholder: "Add a task", defaults: ComposerDefaults(dueDate: app.composerDay ?? tomorrow),
                          focusTick: app.inlineComposerTick, onAdd: openGroup)
                    .padding(.top, 20)
                    .padding(.bottom, 4)

                if !earlier.isEmpty {
                    GroupHeading(title: "Earlier", count: earlier.count, fold: folds.fold(Self.earlierKey, hiding: earlier, in: app))
                    if !hidesEarlier { CardStack(tasks: earlier, place: .upcoming) }
                }
                ForEach(order, id: \.self) { day in
                    GroupHeading(title: DueFormatter.shared.dayLabel(for: day, now: today), detail: detail(day), strong: true,
                                 count: days[day]?.count ?? 0, fold: folds.fold(Self.key(day), hiding: days[day] ?? [], in: app))
                        .modifier(TaskDrop { drop($0, on: day) })
                        .id(day)
                    if !closed.contains(day) { CardStack(tasks: days[day] ?? [], place: .upcoming) }
                }
                if shown.isEmpty {
                    EmptyNote(title: "Nothing planned yet.", message: "Try “Dentist next tue 3pm” above.")
                }
            }
        }
        .walks((hidesEarlier ? [] : earlier) + order.filter { !closed.contains($0) }.flatMap { days[$0] ?? [] }, in: app)
    }

    private static let earlierKey = "upcoming.earlier"
    private static func key(_ day: Date) -> String { FoldKeys.day("upcoming", day) }

    private func drop(_ ids: [String], on day: Date) -> Bool {
        guard TaskOps.reschedule(ids, to: day, in: context) else { return false }
        folds.open(Self.key(day))
        return true
    }

    /// A new task should never land out of sight.
    private func openGroup(for task: TaskItem) {
        guard let due = task.dueDate else { return }
        folds.open(due < today ? Self.earlierKey : Self.key(due))
    }

    private var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today }

    private func detail(_ day: Date) -> String {
        let away = Calendar.current.dateComponents([.day], from: today, to: day).day ?? 0
        return away < 2 || away > 6
            ? day.formatted(.dateTime.weekday(.wide))
            : day.formatted(.dateTime.day().month(.abbreviated))
    }

    private func week(busy: Set<Date>, proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            pager("chevron.left", "Earlier week", enabled: weekOffset > 0) { weekOffset -= 1 }
            ForEach(0..<7, id: \.self) { i in
                let day = Calendar.current.date(byAdding: .day, value: weekOffset * 7 + i, to: today) ?? today
                WeekDay(day: day, busy: busy.contains(day), selected: app.composerDay == day) {
                    withAnimation(.tidal) {
                        app.composerDay = app.composerDay == day ? nil : day
                        if busy.contains(day) { proxy.scrollTo(day, anchor: .center) }
                    }
                }
                .modifier(TaskDrop(radius: 12) { drop($0, on: day) })
            }
            pager("chevron.right", "Later week", enabled: weekOffset < 51) { weekOffset += 1 }
        }
        .padding(.horizontal, -24)
        .onHover { hoveringWeek = $0 }
        .animation(Motion.standard, value: hoveringWeek)
    }

    private func pager(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.tidal) { action() } } label: {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 44)
        }
        .buttonStyle(QuietButton())
        .disabled(!enabled)
        .opacity(enabled && (hoveringWeek || weekOffset > 0) ? 1 : 0)
        .accessibilityLabel(label)
    }
}

private struct WeekDay: View {
    let day: Date
    let busy: Bool
    let selected: Bool
    let action: () -> Void

    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.weekday(.abbreviated))).font(p.body(12.5)).foregroundStyle(p.quiet)
                Text(day.formatted(.dateTime.day())).font(p.heading(20)).foregroundStyle(p.text)
                Circle().fill(p.tint).frame(width: 4, height: 4).opacity(busy ? 1 : 0)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? p.strongWash : (hovering ? p.wash : .clear)))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(busy ? "Has tasks" : "No tasks")
    }
}

struct CompletedPage: View {
    @Environment(AppState.self) private var app
    @Environment(FoldStore.self) private var folds
    @Query private var tasks: [TaskItem]

    init() {
        var descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { $0.isDone && $0.parent == nil },
            sortBy: [SortDescriptor(\TaskItem.completedAt, order: .reverse)])
        descriptor.fetchLimit = 400
        _tasks = Query(descriptor, animation: Motion.settle)
    }

    var body: some View {
        let shown = tasks.filter(app.isVisible)
        let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.completedAt ?? .distantPast) }
        let order = days.keys.sorted(by: >)
        let closed = Set(order.filter { folds.isClosed(FoldKeys.day("completed", $0)) })

        Page {
            PageTitle("Completed")
            ForEach(order, id: \.self) { day in
                GroupHeading(title: DueFormatter.shared.dayLabel(for: day), count: days[day]?.count ?? 0,
                             fold: folds.fold(FoldKeys.day("completed", day), hiding: days[day] ?? [], in: app))
                if !closed.contains(day) { CardStack(tasks: days[day] ?? [], place: .completed) }
            }
            if shown.isEmpty {
                EmptyNote(title: "Nothing yet.", message: "Finished tasks rest here.")
            }
        }
        .walks(order.filter { !closed.contains($0) }.flatMap { days[$0] ?? [] }, in: app)
    }
}

struct ArchivedPage: View {
    @Environment(\.palette) private var p
    @Query(filter: #Predicate<Project> { $0.isArchived }, sort: \Project.name) private var projects: [Project]

    var body: some View {
        Page {
            PageTitle("Archive").padding(.bottom, 24)
            ForEach(projects) { project in
                HStack {
                    Text(project.name).font(p.body(15)).foregroundStyle(p.text)
                    Spacer()
                    Button("Bring back") { withAnimation(.tidal) { project.isArchived = false } }
                        .buttonStyle(QuietButton())
                }
                .font(p.body(13.5))
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .modifier(CardSurface(radius: 14))
                .padding(.bottom, 8)
            }
            if projects.isEmpty {
                EmptyNote(title: "No archived projects.", message: "Right-click a project to archive it.")
            }
        }
    }
}
