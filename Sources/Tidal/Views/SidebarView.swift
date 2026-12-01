import SwiftData
import SwiftUI

struct SidebarView: View {
    @Binding var selection: SidebarItem?
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<TodoItem> { !$0.isDone }) private var openItems: [TodoItem]
    @Query(sort: \TodoGroup.sortIndex) private var groups: [TodoGroup]

    @State private var editingGroup: TodoGroup?
    @State private var groupPendingDelete: TodoGroup?

    var body: some View {
        @Bindable var app = app
        let counts = SidebarCounts(items: openItems, today: today)

        List(selection: $selection) {
            Section {
                ForEach(SmartList.allCases) { list in
                    Label {
                        Text(list.title)
                    } icon: {
                        Image(systemName: list.symbol)
                            .foregroundStyle(list.tint)
                    }
                    .badge(counts.count(for: list))
                    .tag(SidebarItem.smart(list))
                    .modifier(DropTarget { ids in drop(ids, onto: .smart(list)) })
                }
            }

            Section("Groups") {
                ForEach(groups) { group in
                    Label {
                        Text(group.name)
                    } icon: {
                        Image(systemName: group.symbol)
                            .foregroundStyle(group.color.color)
                    }
                    .badge(counts.groups[group.persistentModelID] ?? 0)
                    .tag(SidebarItem.group(group.persistentModelID))
                    .modifier(DropTarget { ids in drop(ids, onto: .group(group.persistentModelID)) })
                    .contextMenu {
                        Button("Edit Group…") { editingGroup = group }
                        Divider()
                        Button("Delete Group…", role: .destructive) { groupPendingDelete = group }
                    }
                }
                .onMove(perform: moveGroups)
            }
        }
        .listStyle(.sidebar)
        .animation(.tidal, value: groups.map(\.persistentModelID))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                app.showNewGroup = true
            } label: {
                Label("New Group", systemImage: "plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .sheet(isPresented: $app.showNewGroup) {
            GroupEditor(group: nil) { newGroup in
                selection = .group(newGroup.persistentModelID)
            }
        }
        .sheet(item: $editingGroup) { group in
            GroupEditor(group: group)
        }
        .confirmationDialog(
            "Delete “\(groupPendingDelete?.name ?? "")”?",
            isPresented: Binding(
                get: { groupPendingDelete != nil },
                set: { if !$0 { groupPendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Group", role: .destructive) {
                guard let group = groupPendingDelete else { return }
                if selection == .group(group.persistentModelID) { selection = .smart(.inbox) }
                withAnimation(.tidal) { context.delete(group) }
                groupPendingDelete = nil
            }
        } message: {
            Text("Its tasks will move to the Inbox.")
        }
    }

    private func moveGroups(from source: IndexSet, to destination: Int) {
        var ordered = groups
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, group) in ordered.enumerated() {
            group.sortIndex = Double(index)
        }
    }

    /// Dropping tasks on a sidebar row files or schedules them.
    private func drop(_ ids: [String], onto target: SidebarItem) -> Bool {
        let uuids = ids.compactMap(UUID.init(uuidString:))
        guard !uuids.isEmpty else { return false }
        let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate { uuids.contains($0.uuid) })
        guard let items = try? context.fetch(descriptor), !items.isEmpty else { return false }

        let calendar = Calendar.current
        withAnimation(.tidal) {
            for item in items {
                switch target {
                case .smart(.inbox):
                    item.group = nil
                    item.section = nil
                    item.dueDate = nil
                    item.hasTime = false
                case .smart(.today):
                    item.dueDate = today
                    item.hasTime = false
                case .smart(.upcoming):
                    item.dueDate = calendar.date(byAdding: .day, value: 1, to: today)
                    item.hasTime = false
                case .smart(.anytime):
                    break
                case .smart(.logbook):
                    item.isDone = true
                    item.completedAt = .now
                case .group(let id):
                    if let group = context.model(for: id) as? TodoGroup, item.group != group {
                        item.group = group
                        item.section = nil
                    }
                }
            }
        }
        return true
    }
}

/// Counts for the sidebar badges, computed in one pass over the open tasks.
struct SidebarCounts {
    var inbox = 0
    var today = 0
    var upcoming = 0
    var anytime = 0
    var groups: [PersistentIdentifier: Int] = [:]

    init(items: [TodoItem], today startOfToday: Date) {
        let startOfTomorrow = Calendar.current.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        for item in items {
            anytime += 1
            if let due = item.dueDate {
                if due < startOfTomorrow { today += 1 } else { upcoming += 1 }
            }
            if let group = item.group {
                groups[group.persistentModelID, default: 0] += 1
            } else if item.dueDate == nil {
                inbox += 1
            }
        }
    }

    func count(for list: SmartList) -> Int {
        switch list {
        case .inbox: inbox
        case .today: today
        case .upcoming: 0  // Upcoming is a calendar, not a to-do pile; keep it quiet.
        case .anytime: 0
        case .logbook: 0
        }
    }
}

/// Highlights a sidebar row while tasks are dragged over it.
struct DropTarget: ViewModifier {
    let action: ([String]) -> Bool
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .dropDestination(for: String.self) { items, _ in
                action(items)
            } isTargeted: { targeted in
                withAnimation(.tidal) { isTargeted = targeted }
            }
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor.opacity(0.22))
                    .padding(.horizontal, -6)
                    .opacity(isTargeted ? 1 : 0)
            }
            .scaleEffect(isTargeted ? 1.03 : 1)
    }
}
