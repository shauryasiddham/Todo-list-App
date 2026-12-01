import SwiftData
import SwiftUI
import TidalCore

/// Todoist-style round checkbox: ring tinted by priority, fills on completion, confetti optional.
struct PriorityCheck: View {
    let task: TaskItem
    var explicitSize: CGFloat?

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var hovering = false

    init(task: TaskItem, size: CGFloat? = nil) {
        self.task = task
        self.explicitSize = size
    }

    private var size: CGFloat { explicitSize ?? CGFloat(layout.checkboxSize) }

    var body: some View {
        let checked = app.isChecked(task)
        let tint = Priority.color(task.priority)

        Button {
            app.toggle(task, in: context)
        } label: {
            ZStack {
                Circle()
                    .fill(tint.opacity(task.priority < 4 ? 0.12 : 0))
                Circle()
                    .strokeBorder(tint.opacity(task.priority < 4 ? 1 : 0.55), lineWidth: task.priority < 4 ? 1.8 : 1.3)
                Circle()
                    .fill(task.priority < 4 ? tint : theme.accentColor)
                    .scaleEffect(checked ? 1 : 0.15)
                    .opacity(checked ? 1 : 0)
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(checked ? Color.white : tint)
                    .opacity(checked ? 1 : (hovering ? 0.8 : 0))
                    .scaleEffect(checked || hovering ? 1 : 0.5)
            }
            .frame(width: size, height: size)
            .contentShape(Circle().inset(by: -5))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .overlay {
            if let tick = app.bursts[task.uuid] {
                switch Prefs.effect {
                case .confetti:
                    ConfettiBurst(colors: [tint == .secondary ? theme.accentColor : tint, theme.accentColor, .yellow, .pink])
                        .id(tick)
                case .ripple:
                    RippleBurst(color: tint == .secondary ? theme.accentColor : tint).id(tick)
                case .slide, .none:
                    EmptyView()
                }
            }
        }
        .animation(.tidalPop, value: checked)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(checked ? "Mark as not done" : "Complete")
    }
}

/// Coloured date label, Todoist palette: red overdue, green today, orange tomorrow, purple this week.
struct DateChip: View {
    let date: Date
    let hasTime: Bool
    var recurring = false

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    var body: some View {
        let style = Self.style(for: date, hasTime: hasTime)
        HStack(spacing: 3) {
            Image(systemName: recurring ? "arrow.triangle.2.circlepath" : "calendar")
                .font(theme.sized(layout.metaSize - 2, .semibold))
            Text(DueFormatter.shared.label(for: date, hasTime: hasTime))
                .font(theme.sized(layout.metaSize))
                .monospacedDigit()
        }
        .foregroundStyle(style)
        .lineLimit(1)
    }

    static func style(for date: Date, hasTime: Bool) -> Color {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let day = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        if day < today || (hasTime && date < .now) { return CodableColor(hex: 0xEF4444).color }
        switch days {
        case 0: return CodableColor(hex: 0x16A34A).color
        case 1: return CodableColor(hex: 0xEA580C).color
        case 2...6: return CodableColor(hex: 0x8B5CF6).color
        default: return .secondary
        }
    }
}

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

/// Small pill buttons used by the composer and detail sheet.
struct PillLabel: View {
    let title: String
    let symbol: String
    var color: Color = .secondary

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(layout.chipRadius), style: .continuous)
        HStack(spacing: 4) {
            Image(systemName: symbol).font(theme.sized(layout.metaSize - 1, .semibold))
            Text(title).font(theme.sized(layout.metaSize)).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.05), in: shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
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
