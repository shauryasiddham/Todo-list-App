import Foundation
import SwiftData
import SwiftUI

enum SmartList: String, CaseIterable, Identifiable, Hashable {
    case inbox, today, upcoming, anytime, logbook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .anytime: "Anytime"
        case .logbook: "Logbook"
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray.fill"
        case .today: "star.fill"
        case .upcoming: "calendar"
        case .anytime: "square.stack.3d.up.fill"
        case .logbook: "checkmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .inbox: .blue
        case .today: .yellow
        case .upcoming: .red
        case .anytime: .teal
        case .logbook: .green
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .inbox: "1"
        case .today: "2"
        case .upcoming: "3"
        case .anytime: "4"
        case .logbook: "5"
        }
    }

    var emptyTitle: String {
        switch self {
        case .inbox: "Inbox zero"
        case .today: "All clear for today"
        case .upcoming: "Nothing scheduled"
        case .anytime: "Nothing to do"
        case .logbook: "No completed tasks yet"
        }
    }

    var emptyMessage: String {
        switch self {
        case .inbox: "New tasks without a group or date land here."
        case .today: "Enjoy the calm, or add something below."
        case .upcoming: "Try “Dentist next tue 3pm” in the bar below."
        case .anytime: "Every open task shows up here."
        case .logbook: "Checked-off tasks are kept here."
        }
    }

    var emptySymbol: String {
        switch self {
        case .inbox: "tray"
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .anytime: "sparkles"
        case .logbook: "checkmark.seal"
        }
    }
}

enum SidebarItem: Hashable {
    case smart(SmartList)
    case group(PersistentIdentifier)
}

/// The fetches behind each list. Only the visible list's tasks are loaded.
enum Queries {
    static func descriptor(for item: SidebarItem, today: Date, calendar: Calendar = .current) -> FetchDescriptor<TodoItem> {
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let distantFuture = Date.distantFuture
        let distantPast = Date.distantPast

        switch item {
        case .smart(.inbox):
            return FetchDescriptor(
                predicate: #Predicate<TodoItem> { !$0.isDone && $0.group == nil && $0.dueDate == nil },
                sortBy: [SortDescriptor(\.sortIndex)]
            )
        case .smart(.today):
            return FetchDescriptor(
                predicate: #Predicate<TodoItem> { !$0.isDone && ($0.dueDate ?? distantFuture) < startOfTomorrow },
                sortBy: [SortDescriptor(\.sortIndex)]
            )
        case .smart(.upcoming):
            return FetchDescriptor(
                predicate: #Predicate<TodoItem> { !$0.isDone && ($0.dueDate ?? distantPast) >= startOfTomorrow },
                sortBy: [SortDescriptor(\.sortIndex)]
            )
        case .smart(.anytime):
            return FetchDescriptor(
                predicate: #Predicate<TodoItem> { !$0.isDone },
                sortBy: [SortDescriptor(\.sortIndex)]
            )
        case .smart(.logbook):
            var d = FetchDescriptor(
                predicate: #Predicate<TodoItem> { $0.isDone },
                sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
            )
            d.fetchLimit = 500
            return d
        case .group(let groupID):
            return FetchDescriptor(
                predicate: #Predicate<TodoItem> { !$0.isDone && $0.group?.persistentModelID == groupID },
                sortBy: [SortDescriptor(\.sortIndex)]
            )
        }
    }
}
