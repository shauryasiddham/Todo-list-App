import SwiftData
import SwiftUI
import TidalCore

/// The round checkbox. The tick draws itself; the ring takes the priority colour when noticed.
struct CheckCircle: View {
    let checked: Bool
    var tint: Color?
    var size: Double = 20
    let label: String
    let action: () -> Void

    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if checked || hovering { Circle().fill(checked ? p.tint : p.strongWash) }
                Circle().strokeBorder(checked ? p.tint : (tint ?? p.circle), lineWidth: 1.5)
                Tick()
                    .trim(from: 0, to: checked ? 1 : 0)
                    .stroke(p.onTint, style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size, height: size)
            .contentShape(Circle().inset(by: -7))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.standard, value: checked)
        .animation(Motion.quick, value: hovering)
        .accessibilityLabel(label)
        .accessibilityValue(checked ? "Done" : "Not done")
    }
}

private struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.minX + r.width * 0.30, y: r.minY + r.height * 0.52))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.66))
        path.addLine(to: CGPoint(x: r.minX + r.width * 0.71, y: r.minY + r.height * 0.37))
        return path
    }
}

/// A card's surface, as the design describes it: at rest, noticed, selected or open.
struct CardSurface: ViewModifier {
    var hovering = false
    var selected = false
    var open = false
    var radius: Double
    var priority = 4
    var project: Color?
    /// Joined cards share edges with their neighbours.
    var first = true, last = true

    @Environment(\.palette) private var p
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let d = p.design
        let noticed = hovering || selected || open
        let whole = first && last
        // Plain rounded rectangles are much cheaper to draw than custom outlines.
        let shape = whole ? AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            : AnyShape(SliceShape(first: first, last: last, radius: radius))
        let lifted = noticed && (d.lifts || open)
        content
            .background {
                if shadow(lifted) > 0 {
                    shape.fill(p.cardFill(noticed: noticed))
                        .shadow(color: .black.opacity(shadow(lifted)), radius: open ? 16 : 9, y: open ? 8 : 5)
                } else {
                    fill(whole, p.cardFill(noticed: noticed))
                }
                if p.projectAmount > 0, let project { shape.fill(project.opacity(p.projectAmount)) }
                let amount = open ? 0 : p.tintAmount(hovering: hovering, selected: selected)
                if amount > 0 { shape.fill(p.highlight(priority: priority, project: project).opacity(amount)) }
            }
            .overlay(alignment: .leading) {
                if d.priorityStrip > 0, let color = p.priority(priority) {
                    Rectangle().fill(color).frame(width: d.priorityStrip)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if d.cardBorderWidth > 0 && whole {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(p.cardEdge(noticed: noticed), lineWidth: d.cardBorderWidth)
                        .allowsHitTesting(false)
                } else if d.cardBorderWidth > 0 {
                    SliceEdge(first: first, last: last, radius: radius)
                        .stroke(p.cardEdge(noticed: noticed), lineWidth: d.cardBorderWidth)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(p.cardEdge(noticed: false)).frame(height: 1).allowsHitTesting(false) }
            }
            .offset(y: noticed && !open && whole && d.lifts && !reduceMotion ? -1 : 0)
    }

    @ViewBuilder
    private func fill(_ whole: Bool, _ color: Color) -> some View {
        if whole {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(color)
        } else {
            SliceShape(first: first, last: last, radius: radius).fill(color)
        }
    }

    private func shadow(_ lifted: Bool) -> Double {
        let strength = p.design.cardShadow
        return lifted ? p.lift * strength * 2 : p.lift * max(strength - 0.5, 0) * 1.2
    }
}

/// Which facts a card needs to state, given where it is.
enum CardPlace {
    case today, upcoming, project, completed
    var showsDay: Bool { self == .project }
}

/// One task as its own card. Click anywhere to open it.
struct TaskCardView: View {
    let task: TaskItem
    var place: CardPlace
    var first = true, last = true

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @AppStorage(Prefs.openStyle) private var openStyle: OpenStyle = .grow
    @AppStorage(Prefs.showProject) private var showProject = true
    @AppStorage(Prefs.showSubtaskCount) private var showSubtasks = true
    @AppStorage(Prefs.showCommentCount) private var showComments = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var hovering = false
    @State private var dropTarget = false

    var body: some View {
        let id = task.persistentModelID
        let chosen = app.detailTaskID == id
        let grown = chosen && openStyle == .grow
        let selected = app.selectedTaskID == id
        let noticed = hovering || selected || chosen
        let checked = app.isChecked(task)
        let joined = p.design.cardStyle == .joined && !grown
        let project = task.project.flatMap { $0.isInbox ? nil : $0.color.color }

        VStack(alignment: .leading, spacing: 0) {
            line(checked: checked, noticed: noticed, grown: grown)
            if grown {
                TaskDetailView(task: task, showsTitle: false)
                    .modifier(SnapshotMark(name: "open task"))
                    .padding(.leading, layout.checkboxSize + 13)
                    .padding(.top, 10)
                    .transition(.opacity)
            }
        }
        .padding(.vertical, layout.rowSpacing)
        .padding(.leading, 18)
        .padding(.trailing, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .modifier(CardSurface(hovering: hovering, selected: selected || chosen, open: grown, radius: layout.cardRadius,
                              priority: checked ? 4 : task.priority, project: project,
                              first: !joined || first, last: !joined || last))
        .overlay { selectionRing(selected && !grown) }
        .overlay(alignment: .top) { insertionLine }
        .opacity(checked && place != .completed ? 0.6 : 1)
        .contentShape(.rect(cornerRadius: layout.cardRadius))
        .onTapGesture { app.open(task) }
        .onHover { inside in
            withAnimation(Motion.standard) { hovering = inside }
            if inside { app.hoveredTaskID = id } else if app.hoveredTaskID == id { app.hoveredTaskID = nil }
        }
        .draggable(task.uuid.uuidString) { DragPreview(title: task.title) }
        .dropDestination(for: String.self) { ids, _ in
            return place == .completed ? false : TaskOps.move(ids, before: task, in: context)
        } isTargeted: { dropTarget = $0 }
        .contextMenu { TaskContextMenu(task: task) }
        .accessibilityElement(children: .contain)
    }

    private func line(checked: Bool, noticed: Bool, grown: Bool) -> some View {
        HStack(alignment: .top, spacing: 13) {
            CheckCircle(checked: checked, tint: noticed ? p.priority(task.priority) : nil,
                        size: layout.checkboxSize, label: "Complete \(task.title)") {
                app.toggle(task, in: context)
            }
            .overlay { CompletionBurst(tick: app.bursts[task.uuid], tint: p.tint) }
            titleView(checked: checked, grown: grown)
                .layoutPriority(1) // must be outermost, or the stack ignores it
            if !grown {
                Spacer(minLength: 8)
                facts(noticed: noticed || p.design.alwaysShowDetails)
            }
        }
    }

    @ViewBuilder
    private func titleView(checked: Bool, grown: Bool) -> some View {
        let font = p.body(layout.titleSize)
        if grown {
            @Bindable var task = task
            TextField("Task name", text: $task.title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(font)
                .foregroundStyle(p.text)
                .padding(.top, 1)
        } else {
            Text(task.title.isEmpty ? "Untitled" : task.title)
                .font(font)
                .foregroundStyle(checked ? p.quiet : p.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
                .accessibilityLabel(voiceOver ? [task.title, details].joined(separator: ", ") : task.title)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { app.open(task) }
        }
    }

    /// At rest, only what's pressing. When noticed, everything, in the same place.
    private func facts(noticed: Bool) -> some View {
        let hint = task.dueDate.flatMap {
            place == .completed ? nil : DueFormatter.shared.hint(for: $0, hasTime: task.hasTime, showsDay: place.showsDay)
        }
        return ZStack(alignment: .trailing) {
            if let hint {
                Text(hint.text)
                    .foregroundStyle(hint.isLate ? p.tintText : p.quiet)
                    .fixedSize()
                    .opacity(noticed ? 0 : 1)
            }
            // Gathering these reads sub-tasks and comments, so only do it for a card that shows them.
            if noticed {
                Text(details)
                    .foregroundStyle(p.design.alwaysShowDetails && hint?.isLate == true ? p.tintText : p.quiet)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // Gives way to a long title before the title has to wrap.
                    .frame(minWidth: 0, maxWidth: layout.listWidth * 0.46, alignment: .trailing)
                    .transition(.opacity.combined(with: .offset(x: 5)))
            }
        }
        .font(p.body(layout.metaSize))
        .monospacedDigit()
        .padding(.top, 3)
        .animation(Motion.standard, value: noticed)
        .accessibilityHidden(true)
    }

    private var details: String {
        var parts: [String] = []
        if let due = task.dueDate {
            let f = DueFormatter.shared
            let isToday = Calendar.current.isDateInToday(due)
            if !(place == .today && isToday) && place != .completed { parts.append(f.dayLabel(for: due)) }
            if task.hasTime { parts.append(f.timeLabel(for: due)) }
        }
        if let rule = task.recurrence { parts.append("Repeats \(rule.spoken)") }
        if showProject, place != .project, let project = task.project {
            parts.append(project.isInbox ? "Inbox" : project.name)
        }
        let total = task.subtasks.count
        if showSubtasks, total > 0 { parts.append("\(total - task.openSubtaskCount) of \(total) done") }
        let comments = task.comments.count
        if showComments, comments > 0 { parts.append(comments == 1 ? "1 comment" : "\(comments) comments") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func selectionRing(_ on: Bool) -> some View {
        if on {
            if p.design.cardStyle == .joined {
                // Inside the row, so the next one can't cover it.
                SliceShape(first: first, last: last, radius: max(layout.cardRadius - 1, 0))
                    .stroke(p.tint, lineWidth: 2)
                    .padding(1)
                    .allowsHitTesting(false)
            } else {
                RoundedRectangle(cornerRadius: layout.cardRadius + 3, style: .continuous)
                    .strokeBorder(p.tint, lineWidth: 2)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var insertionLine: some View {
        if dropTarget {
            Capsule()
                .fill(p.tint)
                .frame(height: 2.5)
                .offset(y: p.design.cardStyle == .joined ? -1 : -(p.design.cardGap / 2 + 1))
                .allowsHitTesting(false)
        }
    }
}

struct DragPreview: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 14))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 10))
    }
}

/// The optional completion effects from Advanced settings.
struct CompletionBurst: View {
    let tick: Int?
    let tint: Color

    var body: some View {
        if let tick {
            switch Prefs.effect {
            case .confetti: ConfettiBurst(colors: [tint, .yellow, .pink, .mint]).id(tick)
            case .ripple: RippleBurst(color: tint).id(tick)
            case .slide, .none: EmptyView()
            }
        }
    }
}
