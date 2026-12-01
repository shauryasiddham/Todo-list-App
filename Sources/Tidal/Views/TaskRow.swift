import SwiftUI
import TidalCore

struct TaskRow: View {
    struct Style {
        enum DateDisplay {
            /// Full relative label: "Today", "Fri", "Dec 5 7:00 PM".
            case full
            /// Today list: only show the label when overdue, otherwise just the time if any.
            case overdueOrTime
            /// Upcoming list: rows are already grouped by day, so only the time.
            case timeOnly
            case none
        }

        var date: DateDisplay
        var showGroup: Bool
    }

    let item: TodoItem
    let style: Style

    @Environment(AppState.self) private var app

    var body: some View {
        let checked = app.isChecked(item)
        let pending = checked && !item.isDone

        HStack(alignment: .center, spacing: 11) {
            CheckCircle(checked: checked, priority: item.priority) {
                app.toggle(item)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title.isEmpty ? "Untitled" : item.title)
                    .foregroundStyle(checked ? .secondary : .primary)
                    .strikethrough(checked, color: .secondary)
                    .lineLimit(2)

                if let firstLine = item.notes.firstNonEmptyLine {
                    Text(firstLine)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if item.priority > 0 && !checked {
                Image(systemName: "flag.fill")
                    .font(.caption)
                    .foregroundStyle(Priority.color(item.priority))
                    .transition(.scale.combined(with: .opacity))
            }

            if let chip = dateChip {
                Text(chip.text)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(chip.color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(chip.color.opacity(0.12), in: .capsule)
            }

            if style.showGroup, let group = item.group {
                HStack(spacing: 4) {
                    Circle()
                        .fill(group.color.color)
                        .frame(width: 7, height: 7)
                    Text(group.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 5)
        .opacity(pending ? 0.6 : 1)
        .offset(x: pending ? 4 : 0)
        .animation(.tidal, value: checked)
        .contentShape(.rect)
    }

    private var dateChip: (text: String, color: Color)? {
        guard let due = item.dueDate else { return nil }
        let f = DueFormatter.shared
        let urgency = f.urgency(of: due, hasTime: item.hasTime)
        let color: Color = switch urgency {
        case .overdue: .red
        case .today: .accentColor
        case .soon: .secondary
        case .later: .secondary
        }
        let timeText = due.formatted(date: .omitted, time: .shortened)

        switch style.date {
        case .none:
            return nil
        case .full:
            return (f.label(for: due, hasTime: item.hasTime), color)
        case .overdueOrTime:
            if urgency == .overdue {
                let day = Calendar.current.startOfDay(for: due) < Calendar.current.startOfDay(for: .now)
                return (day ? f.dayLabel(for: due) : timeText, .red)
            }
            return item.hasTime ? (timeText, color) : nil
        case .timeOnly:
            return item.hasTime ? (timeText, .secondary) : nil
        }
    }
}

/// The round checkbox: fills with a springy pop and a soft trackpad tap.
struct CheckCircle: View {
    let checked: Bool
    let priority: Int
    let action: () -> Void

    @State private var hovering = false

    private var fill: Color { priority > 0 ? Priority.color(priority) : .accentColor }
    private var ring: Color { priority > 0 ? Priority.color(priority) : .secondary }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(ring.opacity(hovering ? 0.95 : 0.6), lineWidth: 1.5)
                    .opacity(checked ? 0 : 1)
                Circle()
                    .fill(ring.opacity(hovering && !checked ? 0.12 : 0))
                Circle()
                    .fill(fill.gradient)
                    .scaleEffect(checked ? 1 : 0.2)
                    .opacity(checked ? 1 : 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
                    .scaleEffect(checked ? 1 : 0.3)
                    .opacity(checked ? 1 : 0)
            }
            .frame(width: 18, height: 18)
            .contentShape(Circle().inset(by: -5))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.tidalPop, value: checked)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .sensoryFeedback(trigger: checked) { _, isChecked in
            isChecked && Prefs.hapticsEnabled ? .levelChange : nil
        }
        .accessibilityLabel(checked ? "Completed" : "Not completed")
        .accessibilityAddTraits(.isButton)
    }
}

extension String {
    var firstNonEmptyLine: String? {
        for line in split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}
