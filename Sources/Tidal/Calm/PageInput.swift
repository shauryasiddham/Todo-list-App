import AppKit
import SwiftData
import SwiftUI
import TidalCore

/// The one large input on every page. Type naturally; what's understood is underlined, and the
/// choices appear only once you've started.
struct PageInput: View {
    let placeholder: String
    let defaults: ComposerDefaults
    /// Changes when the page wants the cursor here.
    var focusTick = 0
    var onEscape: () -> Void = {}
    /// Tells the page about a new task, so it can say where it went if that's elsewhere.
    var onAdd: (TaskItem) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @Query(sort: \Project.sortIndex) private var projects: [Project]
    @State private var text = ""
    @State private var overrides = ComposerOverrides()
    @State private var overrideTime = false
    @State private var focused = false

    init(placeholder: String, defaults: ComposerDefaults, focusTick: Int = 0,
         onEscape: @escaping () -> Void = {}, onAdd: @escaping (TaskItem) -> Void = { _ in }) {
        self.placeholder = placeholder
        self.defaults = defaults
        self.focusTick = focusTick
        self.onEscape = onEscape
        self.onAdd = onAdd
    }

    var body: some View {
        let parsed = QuickAddParser().parse(text)
        let started = !text.trimmingCharacters(in: .whitespaces).isEmpty
        let shape = RoundedRectangle(cornerRadius: layout.panelRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 11) {
            TokenHighlightField(
                text: $text, placeholder: placeholder,
                font: p.nsBody(16.5), textColor: NSColor(p.text), placeholderColor: NSColor(p.quiet),
                tokenColor: NSColor(p.tint), focusTick: focusTick,
                onFocus: { focused = $0 }, onSubmit: add, onEscape: escape
            )
            .frame(height: 24)

            HStack(alignment: .bottom, spacing: 10) {
                choices(parsed)
                    .padding(.leading, -7)
                    .opacity(started ? 1 : 0)
                    .offset(y: started ? 0 : -3)
                    .allowsHitTesting(started)
                    .accessibilityHidden(!started)
                Spacer(minLength: 0)
                sendButton(enabled: !parsed.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(.leading, 19)
        .padding(.trailing, 13)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background {
            shape.fill(p.surface).shadow(color: .black.opacity(focused ? p.lift : p.lift * 0.55), radius: focused ? 18 : 13, y: 7)
        }
        .overlay { shape.strokeBorder(focused ? p.strongEdge : p.edge, lineWidth: 1) }
        .animation(Motion.standard, value: started)
        .animation(Motion.standard, value: focused)
    }

    private func choices(_ parsed: ParsedTask) -> some View {
        let due = overrides.dateSet ? overrides.date : (parsed.dueDate ?? defaults.dueDate)
        let hasTime = overrides.dateSet ? overrideTime : parsed.hasTime
        let project = target(parsed)
        return FlowLayout(spacing: 6) {
            DateButton(date: due, hasTime: hasTime, recurrence: overrides.recurrence ?? parsed.recurrence) { date, timed, rule in
                overrides.dateSet = true
                overrides.date = date
                overrides.recurrence = rule
                overrideTime = timed
            }
            PriorityMenu(priority: overrides.priority ?? parsed.priority) { overrides.priority = $0 }
            ProjectMenu(title: project.title, isSet: project.isSet) { chosen, section in
                overrides.project = chosen
                overrides.section = section
            }
            if due != nil {
                ReminderMenu(choice: overrides.reminder, hasTime: hasTime) { overrides.reminder = $0 }
            }
            if let rule = overrides.recurrence ?? parsed.recurrence {
                Text("Repeats \(rule.spoken)").font(p.body(13)).foregroundStyle(p.quiet).padding(.horizontal, 7)
            }
        }
    }

    private func target(_ parsed: ParsedTask) -> (title: String, isSet: Bool) {
        if let project = overrides.project {
            return (project.name + (overrides.section.map { " / \($0.name)" } ?? ""), !project.isInbox)
        }
        if let tag = parsed.projectTag {
            guard let found = TaskFactory.matchProject(tag, in: projects) else {
                return ("New: \(TaskFactory.displayName(for: tag))", true)
            }
            return (found.name, true)
        }
        guard let project = defaults.project, !project.isInbox else { return ("Inbox", false) }
        return (project.name + (defaults.section.map { " / \($0.name)" } ?? ""), true)
    }

    private func sendButton(enabled: Bool) -> some View {
        Button(action: add) {
            Image(systemName: "arrow.up")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(enabled ? p.onTint : p.quiet)
                .frame(width: 31, height: 31)
                .background(enabled ? p.tint : p.strongWash, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .animation(Motion.quick, value: enabled)
        .disabled(!enabled)
        .accessibilityLabel("Add task")
    }

    private func escape() {
        text = ""
        overrides = ComposerOverrides()
        NSApp.keyWindow?.makeFirstResponder(nil)
        onEscape()
    }

    private func add() {
        let parsed = QuickAddParser().parse(text)
        guard let task = TaskFactory.create(from: parsed, defaults: defaults, overrides: overrides,
                                            projects: projects, context: context) else { return }
        if overrides.dateSet {
            task.hasTime = overrideTime
            task.recurrence = overrides.recurrence
        }
        if let project = overrides.project {
            task.project = project
            task.section = overrides.section
        }
        text = ""
        overrides = ComposerOverrides()
        onAdd(task)
    }
}
