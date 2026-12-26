import Foundation

/// When a single task should remind you. Raw values are stored in the database.
public enum ReminderChoice: String, CaseIterable, Sendable, Identifiable {
    case automatic = ""
    case atTime = "0"
    case hourBefore = "1h"
    case dayBefore = "1d"
    case twoDaysBefore = "2d"
    case weekBefore = "1w"
    case off = "off"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: "Automatic"
        case .atTime: "At the time"
        case .hourBefore: "1 hour before"
        case .dayBefore: "1 day before"
        case .twoDaysBefore: "2 days before"
        case .weekBefore: "1 week before"
        case .off: "Off"
        }
    }

    /// Short text for the button that opens the menu.
    public var label: String {
        switch self {
        case .automatic: "Remind me"
        case .off: "No reminder"
        default: "Remind \(title.lowercased())"
        }
    }

    /// Choices that make sense for a task; "1 hour before" needs a time of day.
    public static func options(hasTime: Bool) -> [ReminderChoice] {
        hasTime ? allCases : allCases.filter { $0 != .atTime && $0 != .hourBefore }
    }
}

/// The parts of a task the planner needs.
public struct ReminderTask: Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var due: Date
    public var hasTime: Bool
    public var priority: Int
    public var choice: ReminderChoice
    public var project: String?

    public init(id: UUID = UUID(), title: String, due: Date, hasTime: Bool = false, priority: Int = 4,
                choice: ReminderChoice = .automatic, project: String? = nil) {
        self.id = id
        self.title = title
        self.due = due
        self.hasTime = hasTime
        self.priority = priority
        self.choice = choice
        self.project = project
    }
}

/// One notification: usually about one task, or several that fall at the same minute.
public struct PlannedReminder: Sendable, Equatable {
    public var fireAt: Date
    public var taskIDs: [UUID]
    public var title: String
    public var body: String

    /// Stable, so re-planning replaces rather than duplicates.
    public var key: String { "tidal.\(Int(fireAt.timeIntervalSince1970))" }
}

/// Decides which notifications to schedule. Pure logic: no clock, no system calls.
///
/// Automatic rules:
/// - Date only: the evening before, and the morning of the day.
/// - With a time: an hour before, and at the time.
/// - Priority 1: also three mornings before.
/// - Missed: once, the next morning.
public struct ReminderPlanner: Sendable {
    public var calendar: Calendar
    public var locale: Locale
    public var eveningHour: Int
    public var morningHour: Int

    public init(calendar: Calendar = .current, locale: Locale = .current, eveningHour: Int = 18, morningHour: Int = 9) {
        self.calendar = calendar
        self.locale = locale
        self.eveningHour = eveningHour
        self.morningHour = morningHour
    }

    /// The soonest `limit` reminders after `now`, in order.
    public func plan(_ tasks: [ReminderTask], now: Date, limit: Int = 60) -> [PlannedReminder] {
        var byMoment: [Date: [ReminderTask]] = [:]
        for task in tasks {
            for moment in moments(for: task) where moment > now {
                byMoment[moment, default: []].append(task)
            }
        }
        return byMoment.keys.sorted().prefix(limit).map { moment in
            describe(byMoment[moment] ?? [], at: moment)
        }
    }

    /// Every moment a task would remind you, past ones included.
    public func moments(for task: ReminderTask) -> Set<Date> {
        guard task.choice != .off else { return [] }
        let day = calendar.startOfDay(for: task.due)
        var result: Set<Date> = []
        func add(_ date: Date?) { if let date { result.insert(date) } }

        switch task.choice {
        case .automatic:
            if task.hasTime {
                add(calendar.date(byAdding: .hour, value: -1, to: task.due))
                add(task.due)
            } else {
                add(clock(eveningHour, daysFrom: day, -1))
                add(clock(morningHour, daysFrom: day, 0))
            }
            if task.priority == 1 { add(clock(morningHour, daysFrom: day, -3)) }
        case .atTime:
            add(task.hasTime ? task.due : clock(morningHour, daysFrom: day, 0))
        case .hourBefore:
            add(task.hasTime ? calendar.date(byAdding: .hour, value: -1, to: task.due) : clock(morningHour, daysFrom: day, 0))
        case .dayBefore: add(before(1, task, day))
        case .twoDaysBefore: add(before(2, task, day))
        case .weekBefore: add(before(7, task, day))
        case .off: break
        }

        add(clock(morningHour, daysFrom: day, 1))
        return result
    }

    private func before(_ days: Int, _ task: ReminderTask, _ day: Date) -> Date? {
        task.hasTime
            ? calendar.date(byAdding: .day, value: -days, to: task.due)
            : clock(eveningHour, daysFrom: day, -days)
    }

    private func clock(_ hour: Int, daysFrom day: Date, _ offset: Int) -> Date? {
        calendar.date(byAdding: .day, value: offset, to: day)
            .flatMap { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: $0) }
    }

    // MARK: Wording

    private func describe(_ tasks: [ReminderTask], at moment: Date) -> PlannedReminder {
        let sorted = tasks.sorted { ($0.priority, $0.due, $0.title) < ($1.priority, $1.due, $1.title) }
        let ids = sorted.map(\.id)
        if sorted.count == 1, let task = sorted.first {
            let body = [phrase(task, at: moment), task.project].compactMap { $0 }.joined(separator: " · ")
            return PlannedReminder(fireAt: moment, taskIDs: ids, title: task.title, body: body)
        }
        let days = Set(sorted.map { dayOffset($0, at: moment) })
        let title: String
        switch days.count == 1 ? days.first : nil {
        case 0?: title = "\(sorted.count) tasks due today"
        case 1?: title = "\(sorted.count) tasks due tomorrow"
        case let n? where n > 1: title = "\(sorted.count) tasks due in \(n) days"
        case _?: title = "\(sorted.count) tasks were due yesterday"
        case nil: title = "\(sorted.count) tasks need a look"
        }
        let shown = sorted.prefix(3).map(\.title).joined(separator: ", ")
        let extra = sorted.count > 3 ? " and \(sorted.count - 3) more" : ""
        return PlannedReminder(fireAt: moment, taskIDs: ids, title: title, body: shown + extra)
    }

    private func dayOffset(_ task: ReminderTask, at moment: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: moment),
                                to: calendar.startOfDay(for: task.due)).day ?? 0
    }

    private func phrase(_ task: ReminderTask, at moment: Date) -> String {
        let time = task.hasTime ? DueFormatter(calendar: calendar, locale: locale).timeLabel(for: task.due) : nil
        switch dayOffset(task, at: moment) {
        case ..<0: return "Was due yesterday"
        case 0:
            guard let time else { return "Due today" }
            return moment >= task.due ? "Due now" : "Due at \(time)"
        case 1: return time.map { "Due tomorrow at \($0)" } ?? "Due tomorrow"
        case let n: return "Due in \(n) days"
        }
    }
}
