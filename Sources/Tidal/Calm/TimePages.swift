import SwiftData
import SwiftUI
import TidalCore

struct TodayPage: View {
    let today: Date

    @Environment(AppState.self) private var app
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
                CardStack(tasks: earlier, place: .today)
            }
            if !now.isEmpty {
                let headed = !earlier.isEmpty || p.design.sectionStyle != .none
                if headed { GroupHeading(title: "Today", count: now.count) } else { Color.clear.frame(height: 24) }
                CardStack(tasks: now, place: .today, inSection: headed)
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
        .walks(earlier + now, in: app)
    }

    private func earlierHeading(_ tasks: [TaskItem]) -> some View {
        GroupHeading(title: "Earlier", count: tasks.count) {
            Button("Move to today") { moveToToday(tasks) }
                .buttonStyle(QuietButton())
                .font(p.body(13))
                .fixedSize()
        }
    }

    private func moveToToday(_ tasks: [TaskItem]) {
        let before = tasks.map { ($0, $0.dueDate) }
        for task in tasks { TaskOps.schedule(task, today) }
        app.say("Moved to today.") {
            withAnimation(.tidal) { for (task, date) in before { task.dueDate = date } }
        }
    }

    private func announce(_ task: TaskItem) {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        if let due = task.dueDate, due < tomorrow { return }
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

        ScrollViewReader { proxy in
            Page {
                PageTitle("Upcoming")
                week(busy: Set(order), proxy: proxy).padding(.top, 20)
                PageInput(placeholder: "Add a task", defaults: ComposerDefaults(dueDate: app.composerDay ?? tomorrow),
                          focusTick: app.inlineComposerTick)
                    .padding(.top, 20)
                    .padding(.bottom, 4)

                if !earlier.isEmpty {
                    GroupHeading(title: "Earlier", count: earlier.count)
                    CardStack(tasks: earlier, place: .upcoming)
                }
                ForEach(order, id: \.self) { day in
                    GroupHeading(title: DueFormatter.shared.dayLabel(for: day, now: today), detail: detail(day), strong: true,
                                 count: days[day]?.count ?? 0)
                        .modifier(TaskDrop { TaskOps.reschedule($0, to: day, in: context) })
                        .id(day)
                    CardStack(tasks: days[day] ?? [], place: .upcoming)
                }
                if shown.isEmpty {
                    EmptyNote(title: "Nothing planned yet.", message: "Try “Dentist next tue 3pm” above.")
                }
            }
        }
        .walks(earlier + order.flatMap { days[$0] ?? [] }, in: app)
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
                .modifier(TaskDrop(radius: 12) { TaskOps.reschedule($0, to: day, in: context) })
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

        Page {
            PageTitle("Completed")
            ForEach(order, id: \.self) { day in
                GroupHeading(title: DueFormatter.shared.dayLabel(for: day), count: days[day]?.count ?? 0)
                CardStack(tasks: days[day] ?? [], place: .completed)
            }
            if shown.isEmpty {
                EmptyNote(title: "Nothing yet.", message: "Finished tasks rest here.")
            }
        }
        .walks(order.flatMap { days[$0] ?? [] }, in: app)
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
