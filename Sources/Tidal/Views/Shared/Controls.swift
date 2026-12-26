import SwiftData
import SwiftUI
import TidalCore

/// A coloured `#` mark for projects.
struct ProjectDot: View {
    let color: Color
    var size: CGFloat = 13

    var body: some View {
        Image(systemName: "number")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(color)
    }
}

extension DueFormatter {
    @MainActor static let shared = DueFormatter()
}

/// Common date shortcuts.
enum QuickDates {
    static var today: Date { Calendar.current.startOfDay(for: .now) }
    static var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today }
    static var weekend: Date {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: today)
        if wd == 7 || wd == 1 { return today }
        return cal.date(byAdding: .day, value: 7 - wd, to: today) ?? today
    }
    static var nextWeek: Date {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: today)
        let delta = (2 - wd + 7) % 7
        return cal.date(byAdding: .day, value: delta == 0 ? 7 : delta, to: today) ?? today
    }
}

/// Menu for picking a due date, shared by rows, composer and detail.
struct DateMenuItems: View {
    let set: (Date?) -> Void

    var body: some View {
        Button { set(QuickDates.today) } label: { Label("Today", systemImage: "calendar.circle") }
        Button { set(QuickDates.tomorrow) } label: { Label("Tomorrow", systemImage: "sun.max") }
        Button { set(QuickDates.weekend) } label: { Label("This weekend", systemImage: "sofa") }
        Button { set(QuickDates.nextWeek) } label: { Label("Next week", systemImage: "arrow.right.circle") }
        Divider()
        Button { set(nil) } label: { Label("No date", systemImage: "nosign") }
    }
}

struct PriorityMenuItems: View {
    let set: (Int) -> Void

    var body: some View {
        ForEach(1...4, id: \.self) { p in
            Button { set(p) } label: {
                Label(Priority.title(p), systemImage: p == 4 ? "flag" : "flag.fill")
            }
        }
    }
}
