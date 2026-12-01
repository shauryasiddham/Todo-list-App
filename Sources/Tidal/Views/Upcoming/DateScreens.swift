import SwiftData
import SwiftUI
import TidalCore

/// Today: overdue on top (with "Reschedule"), then today's tasks.
struct TodayScreen: View {
    let today: Date

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Query private var tasks: [TaskItem]
    @State private var overdueCollapsed = false

    init(today: Date) {
        self.today = today
        let end = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        let far = Date.distantFuture
        _tasks = Query(
            filter: #Predicate<TaskItem> { !$0.isDone && $0.parent == nil && ($0.dueDate ?? far) < end },
            sort: [SortDescriptor(\TaskItem.dueDate), SortDescriptor(\TaskItem.priority), SortDescriptor(\TaskItem.sortIndex)],
            animation: .tidal
        )
    }

    var body: some View {
        let overdue = tasks.filter { ($0.dueDate ?? today) < today }
        let due = tasks.filter { ($0.dueDate ?? today) >= today }

        ScreenScroll {
            ScreenHeader(title: "Today",
                         subtitle: today.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)),
                         symbol: nil) {
                Text(tasks.count == 1 ? "1 task" : "\(tasks.count) tasks")
                    .font(theme.metaFont)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            if !overdue.isEmpty {
                HStack {
                    Button {
                        withAnimation(.tidal) { overdueCollapsed.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .rotationEffect(.degrees(overdueCollapsed ? 0 : 90))
                            Text("Overdue").font(theme.headlineFont)
                            Text("\(overdue.count)").font(theme.metaFont).foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button("Reschedule") {
                        for task in overdue { TaskOps.schedule(task, today) }
                    }
                    .buttonStyle(.plain)
                    .font(theme.metaFont.weight(.semibold))
                    .foregroundStyle(theme.accentColor)
                }
                .padding(.top, 14)
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }

                if !overdueCollapsed {
                    ForEach(overdue) { TaskRowView(task: $0) }
                }

                HStack(spacing: 6) {
                    Text(today.formatted(.dateTime.day().month(.abbreviated)))
                    Text("·")
                    Text("Today")
                    Text("·")
                    Text(today.formatted(.dateTime.weekday(.wide)))
                }
                .font(theme.headlineFont)
                .padding(.top, 22)
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
            }

            ForEach(due) { TaskRowView(task: $0) }
            InlineAddTask(defaults: ComposerDefaults(dueDate: today), listenToShortcut: true)

            if tasks.isEmpty {
                EmptyListView(title: "You’re all done for today",
                              message: "Enjoy the rest of your day — or plan ahead in Upcoming.",
                              symbol: "sun.max")
            }
        }
    }
}

/// Upcoming: a week strip over a continuous day-by-day list. Drop tasks on a day to reschedule.
struct UpcomingScreen: View {
    let today: Date

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @Query private var tasks: [TaskItem]
    @State private var weekStart: Date
    @State private var selectedDay: Date

    private static let daysShown = 42

    init(today: Date) {
        self.today = today
        let far = Date.distantPast
        _tasks = Query(
            filter: #Predicate<TaskItem> { !$0.isDone && $0.parent == nil && ($0.dueDate ?? far) > far },
            sort: [SortDescriptor(\TaskItem.dueDate), SortDescriptor(\TaskItem.sortIndex)],
            animation: .tidal
        )
        _weekStart = State(initialValue: Self.monday(of: today))
        _selectedDay = State(initialValue: today)
    }

    static func monday(of date: Date) -> Date {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        let wd = cal.component(.weekday, from: day)
        let back = (wd + 5) % 7
        return cal.date(byAdding: .day, value: -back, to: day) ?? day
    }

    private var byDay: [Date: [TaskItem]] {
        Dictionary(grouping: tasks) { Calendar.current.startOfDay(for: $0.dueDate ?? today) }
    }

    var body: some View {
        let grouped = byDay
        let overdue = tasks.filter { ($0.dueDate ?? today) < today }

        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    ScreenHeader(title: "Upcoming") {
                        HStack(spacing: 4) {
                            Button { shiftWeek(-1, proxy) } label: { Image(systemName: "chevron.left") }
                            Button("Today") { jump(to: today, proxy) }
                            Button { shiftWeek(1, proxy) } label: { Image(systemName: "chevron.right") }
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                    WeekStrip(weekStart: weekStart, selected: selectedDay, today: today,
                              busyDays: Set(grouped.keys)) { day in
                        jump(to: day, proxy)
                    }
                }
                .frame(maxWidth: CGFloat(layout.listWidth))
                .padding(.horizontal, 36)
                .padding(.bottom, 8)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !overdue.isEmpty {
                            DayHeader(day: nil, today: today, count: overdue.count)
                            ForEach(overdue) { TaskRowView(task: $0) }
                        }
                        ForEach(0..<Self.daysShown, id: \.self) { offset in
                            let day = Calendar.current.date(byAdding: .day, value: offset, to: today) ?? today
                            let dayTasks = grouped[day] ?? []
                            DayHeader(day: day, today: today, count: dayTasks.count)
                                .id(day)
                            ForEach(dayTasks) { TaskRowView(task: $0, showDate: $0.hasTime) }
                            InlineAddTask(defaults: ComposerDefaults(dueDate: day))
                        }
                    }
                    .frame(maxWidth: CGFloat(layout.listWidth), alignment: .leading)
                    .padding(.horizontal, 36)
                    .padding(.bottom, 80)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func jump(to day: Date, _ proxy: ScrollViewProxy) {
        let target = max(Calendar.current.startOfDay(for: day), today)
        selectedDay = target
        withAnimation(.tidal) {
            weekStart = Self.monday(of: target)
            proxy.scrollTo(target, anchor: .top)
        }
    }

    private func shiftWeek(_ delta: Int, _ proxy: ScrollViewProxy) {
        let newStart = Calendar.current.date(byAdding: .day, value: 7 * delta, to: weekStart) ?? weekStart
        jump(to: max(newStart, today), proxy)
        withAnimation(.tidal) { weekStart = newStart }
    }
}

struct DayHeader: View {
    /// nil means "Overdue".
    let day: Date?
    let today: Date
    let count: Int

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 6) {
            if let day {
                Text(day.formatted(.dateTime.day().month(.abbreviated)))
                let label = DueFormatter.shared.dayLabel(for: day, now: today)
                if label == "Today" || label == "Tomorrow" {
                    Text("·"); Text(label)
                }
                Text("·")
                Text(day.formatted(.dateTime.weekday(.wide)))
            } else {
                Text("Overdue").foregroundStyle(CodableColor(hex: 0xEF4444).color)
            }
            Spacer()
            if count > 0 {
                Text("\(count)").font(theme.metaFont).foregroundStyle(.tertiary)
            }
        }
        .font(theme.headlineFont)
        .padding(.top, 22)
        .padding(.bottom, 6)
        .padding(.horizontal, 4)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1) }
        .background {
            RoundedRectangle(cornerRadius: 6).fill(theme.accentColor.opacity(targeted ? 0.14 : 0))
        }
        .dropDestination(for: String.self) { ids, _ in
            guard let day else { return false }
            return TaskOps.reschedule(ids, to: day, in: context)
        } isTargeted: { targeted = $0 }
    }
}

struct WeekStrip: View {
    let weekStart: Date
    let selected: Date
    let today: Date
    let busyDays: Set<Date>
    let onSelect: (Date) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { offset in
                let day = Calendar.current.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                let isSelected = Calendar.current.isDate(day, inSameDayAs: selected)
                let isPast = day < today
                Button {
                    onSelect(day)
                } label: {
                    VStack(spacing: 3) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated)))
                            .font(theme.smallFont)
                            .foregroundStyle(isSelected ? Color.white.opacity(0.9) : .secondary)
                        Text(day.formatted(.dateTime.day()))
                            .font(theme.scaled(15, .semibold))
                            .foregroundStyle(isSelected ? .white : (isPast ? .secondary : .primary))
                        Circle()
                            .fill(isSelected ? Color.white : theme.accentColor)
                            .frame(width: 4, height: 4)
                            .opacity(busyDays.contains(day) ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(theme.accentColor.gradient) : AnyShapeStyle(Color.clear))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isPast)
            }
        }
        .padding(6)
        .themedSurface(theme, radius: CGFloat(layout.panelRadius))
        .animation(.tidal, value: selected)
    }
}

/// Completed tasks, grouped by the day they were finished.
struct CompletedScreen: View {
    @Environment(\.theme) private var theme
    @Query private var tasks: [TaskItem]

    init() {
        var descriptor = FetchDescriptor<TaskItem>(
            predicate: #Predicate { $0.isDone && $0.parent == nil },
            sortBy: [SortDescriptor(\TaskItem.completedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 400
        _tasks = Query(descriptor, animation: .tidal)
    }

    var body: some View {
        let groups = Dictionary(grouping: tasks) { Calendar.current.startOfDay(for: $0.completedAt ?? .distantPast) }

        ScreenScroll {
            ScreenHeader(title: "Completed", subtitle: "\(tasks.count) tasks")
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                Text(DueFormatter.shared.dayLabel(for: day) + " · " + day.formatted(.dateTime.weekday(.wide).day().month()))
                    .font(theme.headlineFont)
                    .padding(.top, 20)
                    .padding(.bottom, 6)
                ForEach(groups[day] ?? []) { TaskRowView(task: $0, showDate: false) }
            }
            if tasks.isEmpty {
                EmptyListView(title: "Nothing completed yet", message: "Checked-off tasks show up here.",
                              symbol: "checkmark.seal")
            }
        }
    }
}
