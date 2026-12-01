import SwiftData
import SwiftUI
import TidalCore

/// The floating Liquid Glass bar at the bottom of every list.
/// Type naturally: "Gym tomorrow 7am #health !2". Recognised bits appear as chips as you type.
struct QuickAddBar: View {
    /// Group to file into when no `#tag` is typed (the group being viewed).
    let defaultGroup: TodoGroup?
    /// The Today list schedules new tasks for today unless a date is typed.
    let defaultToToday: Bool
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query(sort: \TodoGroup.sortIndex) private var groups: [TodoGroup]

    @State private var text = ""
    @State private var addedTick = 0
    @FocusState private var focused: Bool

    var body: some View {
        let parsed = QuickAddParser().parse(text)
        let matchedGroup = parsed.groupTag.flatMap(matchGroup)

        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolEffect(.bounce, value: addedTick)

            TextField("New to-do… try “Gym tomorrow 7am #health !2”", text: $text)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($focused)
                .onSubmit(add)
                .onKeyPress(.escape) {
                    if text.isEmpty { focused = false } else { text = "" }
                    return .handled
                }

            chips(parsed: parsed, matchedGroup: matchedGroup)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .onChange(of: app.quickAddFocusTick) { focused = true }
    }

    // MARK: Chips

    @ViewBuilder
    private func chips(parsed: ParsedTask, matchedGroup: TodoGroup?) -> some View {
        HStack(spacing: 6) {
            if let due = parsed.dueDate {
                Chip(text: DueFormatter.shared.label(for: due, hasTime: parsed.hasTime),
                     symbol: "calendar", color: .accentColor)
                    .transition(.chip)
            } else if defaultToToday && !text.isEmpty {
                Chip(text: "Today", symbol: "star.fill", color: .secondary, faint: true)
                    .transition(.chip)
            }

            if let tag = parsed.groupTag {
                if let group = matchedGroup {
                    Chip(text: group.name, symbol: group.symbol, color: group.color.color)
                        .transition(.chip)
                } else {
                    Chip(text: "New “\(Self.displayName(for: tag))”", symbol: "plus", color: .secondary)
                        .transition(.chip)
                }
            } else if let group = defaultGroup, !text.isEmpty {
                Chip(text: group.name, symbol: group.symbol, color: group.color.color, faint: true)
                    .transition(.chip)
            }

            if parsed.priority > 0 {
                Chip(text: Priority.title(parsed.priority), symbol: "flag.fill", color: Priority.color(parsed.priority))
                    .transition(.chip)
            }
        }
        .animation(.tidal, value: ChipKey(parsed: parsed, hasText: !text.isEmpty))
    }

    // MARK: Actions

    private func add() {
        let parsed = QuickAddParser().parse(text)
        let title = parsed.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        var group = defaultGroup
        if let tag = parsed.groupTag {
            if let existing = matchGroup(tag) {
                group = existing
            } else {
                let created = TodoGroup(name: Self.displayName(for: tag), color: GroupColor.next(after: groups.count),
                                        symbol: "circle.fill")
                context.insert(created)
                group = created
            }
        }

        let item = TodoItem(
            title: title,
            dueDate: parsed.dueDate ?? (defaultToToday ? today : nil),
            hasTime: parsed.hasTime,
            priority: parsed.priority,
            group: group
        )
        withAnimation(.tidal) { context.insert(item) }
        text = ""
        addedTick += 1
    }

    /// Exact match first (ignoring case, spaces and punctuation), then a unique prefix.
    private func matchGroup(_ tag: String) -> TodoGroup? {
        let key = TodoGroup.matchKey(tag)
        guard !key.isEmpty else { return nil }
        if let exact = groups.first(where: { $0.matchKey == key }) { return exact }
        let prefixed = groups.filter { $0.matchKey.hasPrefix(key) }
        return prefixed.count == 1 ? prefixed[0] : nil
    }

    /// "side-project" → "Side project"
    static func displayName(for tag: String) -> String {
        let spaced = tag.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}

/// What the chip row depends on, so it only animates when a chip actually changes.
private struct ChipKey: Equatable {
    var due: Date?
    var hasTime: Bool
    var tag: String?
    var priority: Int
    var hasText: Bool

    init(parsed: ParsedTask, hasText: Bool) {
        due = parsed.dueDate
        hasTime = parsed.hasTime
        tag = parsed.groupTag
        priority = parsed.priority
        self.hasText = hasText
    }
}

struct Chip: View {
    let text: String
    let symbol: String
    let color: Color
    var faint = false

    var body: some View {
        Label(text, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.callout.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(color.opacity(faint ? 0.08 : 0.16), in: .capsule)
            .opacity(faint ? 0.75 : 1)
            .fixedSize()
    }
}

extension AnyTransition {
    static var chip: AnyTransition {
        .scale(scale: 0.7).combined(with: .opacity)
    }
}
