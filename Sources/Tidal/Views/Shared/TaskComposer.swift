import AppKit
import SwiftData
import SwiftUI
import TidalCore

/// Where a new task goes when the text doesn't say otherwise.
struct ComposerDefaults {
    var project: Project?
    var section: TaskSection?
    var parent: TaskItem?
    var dueDate: Date?
}

/// Creates tasks from quick-add text, resolving `#project` and `/section`.
@MainActor
enum TaskFactory {
    static func matchProject(_ tag: String, in projects: [Project]) -> Project? {
        let key = Project.matchKey(tag)
        guard !key.isEmpty else { return nil }
        let live = projects.filter { !$0.isArchived }
        if let exact = live.first(where: { $0.matchKey == key }) { return exact }
        let prefixed = live.filter { $0.matchKey.hasPrefix(key) }
        return prefixed.count == 1 ? prefixed[0] : nil
    }

    static func matchSection(_ tag: String, in project: Project?) -> TaskSection? {
        guard let project else { return nil }
        let key = Project.matchKey(tag)
        return project.sections.first { Project.matchKey($0.name) == key }
            ?? project.sections.first { Project.matchKey($0.name).hasPrefix(key) }
    }

    static func displayName(for tag: String) -> String {
        let spaced = tag.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    @discardableResult
    static func create(from parsed: ParsedTask, defaults: ComposerDefaults, overrides: ComposerOverrides,
                       projects: [Project], context: ModelContext) -> TaskItem? {
        let title = parsed.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var project = overrides.project ?? defaults.project
        var section = overrides.project == nil ? defaults.section : nil
        if let tag = parsed.projectTag {
            if let found = matchProject(tag, in: projects) {
                project = found
            } else {
                let created = Project(name: displayName(for: tag), color: .next(after: projects.count))
                context.insert(created)
                project = created
            }
            section = nil
        }
        if project == nil { project = TidalStore.inbox(in: context) }
        if let tag = parsed.sectionTag {
            if let found = matchSection(tag, in: project) {
                section = found
            } else if let project {
                let created = TaskSection(name: displayName(for: tag), project: project)
                context.insert(created)
                section = created
            }
        }

        let due: Date? = overrides.dateSet ? overrides.date : (parsed.dueDate ?? defaults.dueDate)
        let task = TaskItem(
            title: title,
            project: defaults.parent?.project ?? project,
            section: defaults.parent?.section ?? section,
            parent: defaults.parent,
            dueDate: due,
            hasTime: overrides.dateSet ? false : parsed.hasTime,
            priority: overrides.priority ?? parsed.priority,
            recurrence: parsed.recurrence
        )
        withAnimation(.tidal) { context.insert(task) }
        return task
    }
}

/// Choices made with the chips under the composer, which win over typed text.
struct ComposerOverrides {
    var dateSet = false
    var date: Date?
    var priority: Int?
    var project: Project?
}

/// The Todoist-style task composer: title with live token highlighting, a description line,
/// and Date / Priority / Project chips.
struct TaskComposer: View {
    let defaults: ComposerDefaults
    var focusTick: Int = 0
    var compact = false
    var onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @Query(sort: \Project.sortIndex) private var projects: [Project]

    @State private var text = ""
    @State private var notes = ""
    @State private var overrides = ComposerOverrides()
    @State private var localFocus = 0

    var body: some View {
        let parsed = QuickAddParser().parse(text)
        let targetProject = resolvedProject(parsed)

        VStack(alignment: .leading, spacing: 8) {
            TokenHighlightField(
                text: $text,
                placeholder: defaults.parent == nil ? "Task name — try “Gym tomorrow 7am #Health p2”" : "Sub-task name",
                fontSize: 15 * theme.textScale,
                weight: .semibold,
                focusTick: focusTick + localFocus,
                tokenColor: tokenColor,
                onSubmit: add,
                onEscape: onClose
            )
            .frame(height: 22)

            if !compact {
                TextField("Description", text: $notes, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(theme.metaFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(1...4)
            }

            HStack(spacing: 6) {
                Menu {
                    DateMenuItems { date in
                        overrides.dateSet = true
                        overrides.date = date
                    }
                } label: {
                    let date = overrides.dateSet ? overrides.date : (parsed.dueDate ?? defaults.dueDate)
                    if let date {
                        PillLabel(title: DueFormatter.shared.label(for: date, hasTime: !overrides.dateSet && parsed.hasTime),
                                  symbol: parsed.recurrence == nil ? "calendar" : "arrow.triangle.2.circlepath",
                                  color: DateChip.style(for: date, hasTime: parsed.hasTime))
                    } else {
                        PillLabel(title: "Date", symbol: "calendar")
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()

                Menu {
                    PriorityMenuItems { overrides.priority = $0 }
                } label: {
                    let p = overrides.priority ?? parsed.priority
                    PillLabel(title: p == 4 ? "Priority" : Priority.short(p),
                              symbol: p == 4 ? "flag" : "flag.fill", color: Priority.color(p))
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()

                if let rule = parsed.recurrence {
                    PillLabel(title: rule.text, symbol: "arrow.triangle.2.circlepath", color: theme.accentColor)
                        .transition(.scale.combined(with: .opacity))
                }

                Spacer(minLength: 8)

                if defaults.parent == nil {
                    Menu {
                        ForEach(projects.filter { !$0.isArchived }) { project in
                            Button {
                                overrides.project = project
                            } label: {
                                Label(project.name, systemImage: project.isInbox ? "tray" : "number")
                            }
                        }
                    } label: {
                        if let targetProject {
                            PillLabel(title: targetProject.name, symbol: targetProject.isInbox ? "tray" : "number",
                                      color: targetProject.isInbox ? .secondary : targetProject.color.color)
                        } else if let tag = parsed.projectTag {
                            PillLabel(title: "New: \(TaskFactory.displayName(for: tag))", symbol: "plus", color: theme.accentColor)
                        } else {
                            PillLabel(title: "Inbox", symbol: "tray")
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .fixedSize()
                }

                Button("Cancel", action: onClose)
                    .buttonStyle(.glass)
                    .controlSize(.small)
                Button("Add task", action: add)
                    .buttonStyle(.glassProminent)
                    .controlSize(.small)
                    .tint(theme.accentColor)
                    .disabled(parsed.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .animation(.tidal, value: parsed.recurrence)
        }
        .padding(12)
        .themedSurface(theme, radius: CGFloat(layout.panelRadius), role: .accent)
    }

    private func resolvedProject(_ parsed: ParsedTask) -> Project? {
        if let p = overrides.project { return p }
        if let tag = parsed.projectTag { return TaskFactory.matchProject(tag, in: projects) }
        return defaults.project
    }

    private func tokenColor(_ kind: TokenKind) -> NSColor {
        switch kind {
        case .date: NSColor(CodableColor(hex: 0x16A34A).color)
        case .recurrence: NSColor(theme.accentColor)
        case .project: NSColor(CodableColor(hex: 0x8B5CF6).color)
        case .section: NSColor(CodableColor(hex: 0x0EA5E9).color)
        case .priority: NSColor(CodableColor(hex: 0xEF4444).color)
        }
    }

    private func add() {
        let parsed = QuickAddParser().parse(text)
        guard let task = TaskFactory.create(from: parsed, defaults: defaults, overrides: overrides,
                                            projects: projects, context: context) else { return }
        task.notes = notes
        text = ""
        notes = ""
        overrides = ComposerOverrides()
        localFocus += 1
    }
}
