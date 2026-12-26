import SwiftData
import SwiftUI
import TidalCore

/// Text that acts as a menu: grey until something is chosen.
struct QuietLabel: View {
    let title: String
    var isSet = false

    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        Text(title)
            .font(p.body(13))
            .lineLimit(1)
            .foregroundStyle(isSet || hovering ? p.text : p.quiet)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(hovering ? p.wash : .clear))
            .contentShape(.rect)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
    }
}

/// Wraps menus in the plain style every property uses.
struct QuietMenu<Items: View>: View {
    let title: String
    var isSet = false
    let name: String
    @ViewBuilder var items: () -> Items

    var body: some View {
        Menu(content: items) { QuietLabel(title: title, isSet: isSet) }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel(name)
            .accessibilityValue(title)
    }
}

/// Due date (which is the deadline), time and repeat, in one small popover.
struct DateButton: View {
    let date: Date?
    let hasTime: Bool
    let recurrence: RecurrenceRule?
    /// Date, whether it has a time, and the repeat rule.
    let onChange: (Date?, Bool, RecurrenceRule?) -> Void

    @Environment(\.palette) private var p
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: { QuietLabel(title: title, isSet: date != nil) }
            .buttonStyle(.plain)
            .popover(isPresented: $showing, arrowEdge: .bottom) {
                DateEditor(date: date, hasTime: hasTime, recurrence: recurrence, onChange: onChange) { showing = false }
                    .environment(\.palette, p)
            }
            .accessibilityLabel("Due date")
            .accessibilityValue(title)
    }

    private var title: String {
        guard let date else { return "Date" }
        let f = DueFormatter.shared
        return f.dayLabel(for: date) + (hasTime ? ", \(f.timeLabel(for: date))" : "")
    }
}

private struct DateEditor: View {
    let onChange: (Date?, Bool, RecurrenceRule?) -> Void
    let close: () -> Void

    @Environment(\.palette) private var p
    @State private var date: Date?
    @State private var hasTime: Bool
    @State private var recurrence: RecurrenceRule?
    @State private var repeatText: String

    init(date: Date?, hasTime: Bool, recurrence: RecurrenceRule?,
         onChange: @escaping (Date?, Bool, RecurrenceRule?) -> Void, close: @escaping () -> Void) {
        self.onChange = onChange
        self.close = close
        _date = State(initialValue: date)
        _hasTime = State(initialValue: hasTime)
        _recurrence = State(initialValue: recurrence)
        _repeatText = State(initialValue: recurrence?.text ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 2) {
                quick("Today", QuickDates.today)
                quick("Tomorrow", QuickDates.tomorrow)
                quick("Weekend", QuickDates.weekend)
                quick("Next week", QuickDates.nextWeek)
            }
            DatePicker("Due date", selection: dayBinding, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Toggle("Time", isOn: timeBinding).toggleStyle(.switch).controlSize(.small)
                Spacer()
                if hasTime {
                    DatePicker("Time", selection: dayBinding, displayedComponents: .hourAndMinute).labelsHidden()
                }
            }
            HStack {
                Text("Repeat")
                TextField("every monday", text: $repeatText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(applyRepeat)
            }
            if !repeatText.isEmpty, RecurrenceRule(repeatText) == nil {
                Text("Try “every day”, “every weekday” or “every 2 weeks”.")
                    .font(p.body(12))
                    .foregroundStyle(p.quiet)
            }
            HStack {
                Button("Remove date") {
                    onChange(nil, false, nil)
                    close()
                }
                .disabled(date == nil)
                Spacer()
                Button("Done") {
                    applyRepeat()
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .font(p.body(13))
        .tint(p.tint)
        .padding(16)
        .frame(width: 300)
    }

    private func quick(_ title: String, _ day: Date) -> some View {
        Button {
            set(day: day)
            close()
        } label: {
            QuietLabel(title: title)
        }
        .buttonStyle(.plain)
    }

    private var dayBinding: Binding<Date> {
        Binding(get: { date ?? QuickDates.today }, set: { value in
            date = hasTime ? value : Calendar.current.startOfDay(for: value)
            onChange(date, hasTime, recurrence)
        })
    }

    private var timeBinding: Binding<Bool> {
        Binding(get: { hasTime }, set: { on in
            let calendar = Calendar.current
            let day = date ?? QuickDates.today
            hasTime = on
            let hour = min(calendar.component(.hour, from: .now) + 1, 23)
            date = on ? calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) : calendar.startOfDay(for: day)
            onChange(date, on, recurrence)
        })
    }

    private func set(day: Date) {
        let calendar = Calendar.current
        if hasTime, let old = date {
            let t = calendar.dateComponents([.hour, .minute], from: old)
            date = calendar.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: day)
        } else {
            date = day
        }
        onChange(date, hasTime, recurrence)
    }

    private func applyRepeat() {
        let text = repeatText.trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            guard recurrence != nil else { return }
            recurrence = nil
        } else if let rule = RecurrenceRule(text) {
            recurrence = rule
            if date == nil { date = rule.firstOccurrence(onOrAfter: .now, calendar: .current) }
        } else {
            return
        }
        onChange(date, hasTime, recurrence)
    }
}

struct PriorityMenu: View {
    let priority: Int
    let onChange: (Int) -> Void

    var body: some View {
        QuietMenu(title: priority < 4 ? "Priority \(priority)" : "Priority", isSet: priority < 4, name: "Priority") {
            ForEach(1...3, id: \.self) { n in Button("Priority \(n)") { onChange(n) } }
            Divider()
            Button("None") { onChange(4) }
        }
    }
}

struct ReminderMenu: View {
    let choice: ReminderChoice
    let hasTime: Bool
    let onChange: (ReminderChoice) -> Void

    var body: some View {
        QuietMenu(title: choice.label, isSet: choice != .automatic, name: "Reminder") {
            ForEach(ReminderChoice.options(hasTime: hasTime)) { option in
                Button {
                    onChange(option)
                } label: {
                    if option == choice { Label(option.title, systemImage: "checkmark") } else { Text(option.title) }
                }
            }
        }
    }
}

struct ProjectMenu: View {
    let title: String
    let isSet: Bool
    let onChange: (Project, TaskSection?) -> Void

    @Query(sort: \Project.sortIndex) private var projects: [Project]

    init(title: String, isSet: Bool, onChange: @escaping (Project, TaskSection?) -> Void) {
        self.title = title
        self.isSet = isSet
        self.onChange = onChange
    }

    var body: some View {
        QuietMenu(title: title, isSet: isSet, name: "Project") {
            ForEach(projects.filter { !$0.isArchived }) { project in
                if project.sections.isEmpty {
                    Button(project.isInbox ? "Inbox" : project.name) { onChange(project, nil) }
                } else {
                    Menu(project.name) {
                        Button("No section") { onChange(project, nil) }
                        Divider()
                        ForEach(project.sortedSections) { section in
                            Button(section.name) { onChange(project, section) }
                        }
                    }
                }
            }
        }
    }
}

/// Lays short controls in a line, wrapping when there isn't room.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            var last = rows[rows.count - 1]
            let needed = last.items.isEmpty ? size.width : last.width + spacing + size.width
            if needed > width, !last.items.isEmpty {
                rows.append(Row(items: [index], width: size.width, height: size.height))
                continue
            }
            last.items.append(index)
            last.width = needed
            last.height = max(last.height, size.height)
            rows[rows.count - 1] = last
        }
        return rows
    }
}
