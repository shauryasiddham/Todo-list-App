import SwiftData
import SwiftUI
import TidalCore

/// A titled run of rows inside a list (e.g. "Overdue", a day in Upcoming, a group section).
struct Bucket: Identifiable {
    let id: String
    var title: String?
    var subtitle: String?
    var tint: Color?
    var section: TodoSection?
    var items: [TodoItem]
    var reorderable: Bool
}

struct TaskListView: View {
    let selection: SidebarItem
    let today: Date

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context

    @Query private var items: [TodoItem]
    @Query(sort: \TodoGroup.sortIndex) private var groups: [TodoGroup]

    @State private var selectedID: PersistentIdentifier?
    @State private var showNewSection = false
    @State private var sectionName = ""
    @State private var renamingSection: TodoSection?

    init(selection: SidebarItem, today: Date) {
        self.selection = selection
        self.today = today
        _items = Query(Queries.descriptor(for: selection, today: today), animation: .tidal)
    }

    // MARK: Derived

    private var smartList: SmartList? {
        if case .smart(let list) = selection { return list }
        return nil
    }

    private var group: TodoGroup? {
        if case .group(let id) = selection { return context.model(for: id) as? TodoGroup }
        return nil
    }

    private var selectedItem: TodoItem? {
        guard let selectedID else { return nil }
        return items.first { $0.persistentModelID == selectedID }
    }

    private var rowStyle: TaskRow.Style {
        switch smartList {
        case .today: TaskRow.Style(date: .overdueOrTime, showGroup: true)
        case .upcoming: TaskRow.Style(date: .timeOnly, showGroup: true)
        case .logbook: TaskRow.Style(date: .none, showGroup: true)
        case .inbox, .anytime: TaskRow.Style(date: .full, showGroup: true)
        case nil: TaskRow.Style(date: .full, showGroup: false)
        }
    }

    private var buckets: [Bucket] {
        let calendar = Calendar.current
        let formatter = DueFormatter.shared

        switch selection {
        case .smart(.today):
            let overdue = items.filter { ($0.dueDate ?? today) < today }
            let rest = items.filter { ($0.dueDate ?? today) >= today }
            var result: [Bucket] = []
            if !overdue.isEmpty {
                result.append(Bucket(id: "overdue", title: "Overdue", tint: .red, items: overdue, reorderable: true))
            }
            if !rest.isEmpty {
                result.append(Bucket(id: "today", title: overdue.isEmpty ? nil : "Today", items: rest, reorderable: true))
            }
            return result

        case .smart(.upcoming):
            let sorted = items.sorted {
                ($0.dueDate ?? .distantFuture, $0.sortIndex) < ($1.dueDate ?? .distantFuture, $1.sortIndex)
            }
            let byDay = Dictionary(grouping: sorted) { calendar.startOfDay(for: $0.dueDate ?? today) }
            return byDay.keys.sorted().map { day in
                Bucket(
                    id: "day-\(day.timeIntervalSinceReferenceDate)",
                    title: formatter.dayLabel(for: day, now: today),
                    subtitle: day.formatted(.dateTime.weekday(.wide).month(.wide).day()),
                    items: byDay[day] ?? [],
                    reorderable: false
                )
            }

        case .smart(.logbook):
            let byDay = Dictionary(grouping: items) { calendar.startOfDay(for: $0.completedAt ?? .distantPast) }
            return byDay.keys.sorted(by: >).map { day in
                Bucket(
                    id: "done-\(day.timeIntervalSinceReferenceDate)",
                    title: formatter.dayLabel(for: day, now: .now),
                    items: byDay[day] ?? [],
                    reorderable: false
                )
            }

        case .group:
            guard let group else { return [] }
            let loose = items.filter { $0.section == nil }
            var result = [Bucket(id: "loose", items: loose, reorderable: true)]
            for section in group.sortedSections {
                result.append(Bucket(
                    id: "section-\(section.uuid)",
                    title: section.name,
                    section: section,
                    items: items.filter { $0.section == section },
                    reorderable: true
                ))
            }
            return result

        default:
            return [Bucket(id: "all", items: items, reorderable: true)]
        }
    }

    private var header: (title: String, symbol: String, tint: Color, subtitle: String) {
        let count = items.count
        let countText = count == 1 ? "1 task" : "\(count) tasks"
        if let smartList {
            let subtitle = smartList == .today
                ? today.formatted(.dateTime.weekday(.wide).month(.wide).day())
                : (smartList == .logbook ? "\(count) completed" : countText)
            return (smartList.title, smartList.symbol, smartList.tint, subtitle)
        }
        if let group {
            return (group.name, group.symbol, group.color.color, countText)
        }
        return ("", "circle", .secondary, "")
    }

    // MARK: Body

    var body: some View {
        @Bindable var app = app
        let info = self.header

        VStack(alignment: .leading, spacing: 0) {
            ListHeader(title: info.title, symbol: info.symbol, tint: info.tint, subtitle: info.subtitle)

            list
                .overlay {
                    if items.isEmpty && (group?.sections.isEmpty ?? true) {
                        emptyState
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
                .animation(.tidal, value: items.isEmpty)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if smartList != .logbook {
                QuickAddBar(defaultGroup: group, defaultToToday: smartList == .today, today: today)
            }
        }
        .navigationTitle(info.title)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if group != nil {
                    Button {
                        sectionName = ""
                        showNewSection = true
                    } label: {
                        Label("New Section", systemImage: "text.badge.plus")
                    }
                    .help("Add a section to this group")
                }
                Button {
                    withAnimation(.tidal) { app.showInspector.toggle() }
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
                .help("Show or hide task details (⌥⌘I)")
            }
        }
        .inspector(isPresented: $app.showInspector) {
            Group {
                if let item = selectedItem {
                    TaskDetailView(item: item) { delete([item.persistentModelID]) }
                        .id(item.persistentModelID)
                } else {
                    ContentUnavailableView("No Task Selected", systemImage: "checklist",
                                           description: Text("Select a task to see its details."))
                }
            }
            .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
        }
        .alert("New Section", isPresented: $showNewSection) {
            TextField("Section name", text: $sectionName)
            Button("Add") { addSection() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename Section", isPresented: Binding(
            get: { renamingSection != nil },
            set: { if !$0 { renamingSection = nil } }
        )) {
            TextField("Section name", text: $sectionName)
            Button("Rename") {
                let name = sectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { renamingSection?.name = name }
                renamingSection = nil
            }
            Button("Cancel", role: .cancel) { renamingSection = nil }
        }
    }

    private var list: some View {
        List(selection: $selectedID) {
            ForEach(buckets) { bucket in
                Section {
                    ForEach(bucket.items) { item in
                        TaskRow(item: item, style: rowStyle)
                            .tag(item.persistentModelID)
                            .itemProvider { NSItemProvider(object: item.uuid.uuidString as NSString) }
                    }
                    .onMove(perform: mover(for: bucket))
                } header: {
                    if let title = bucket.title {
                        BucketHeader(title: title, subtitle: bucket.subtitle, tint: bucket.tint, count: bucket.items.count)
                            .contextMenu {
                                if let section = bucket.section {
                                    Button("Rename Section…") {
                                        sectionName = section.name
                                        renamingSection = section
                                    }
                                    Button("Delete Section", role: .destructive) {
                                        withAnimation(.tidal) { context.delete(section) }
                                    }
                                }
                            }
                            .modifier(SectionDropTarget(section: bucket.section))
                    }
                }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: PersistentIdentifier.self) { ids in
            TaskContextMenu(ids: ids, items: items, groups: groups, today: today, onDelete: delete)
        } primaryAction: { ids in
            if let id = ids.first {
                selectedID = id
                withAnimation(.tidal) { app.showInspector = true }
            }
        }
        .onKeyPress(.space) {
            guard let item = selectedItem else { return .ignored }
            app.toggle(item)
            return .handled
        }
        .onDeleteCommand {
            if let selectedID { delete([selectedID]) }
        }
    }

    private var emptyState: some View {
        Group {
            if let smartList {
                ContentUnavailableView(smartList.emptyTitle, systemImage: smartList.emptySymbol,
                                       description: Text(smartList.emptyMessage))
            } else {
                ContentUnavailableView("Nothing here yet", systemImage: group?.symbol ?? "circle",
                                       description: Text("Add a task below, or drag tasks onto this group."))
            }
        }
        .symbolRenderingMode(.hierarchical)
        .allowsHitTesting(false)
    }

    // MARK: Actions

    /// Reorders within a bucket by reusing the bucket's own sortIndex values,
    /// so positions relative to tasks outside the bucket stay intact.
    private func move(in bucket: Bucket, from source: IndexSet, to destination: Int) {
        var ordered = bucket.items
        ordered.move(fromOffsets: source, toOffset: destination)
        var slots = bucket.items.map(\.sortIndex).sorted()
        // Make slots strictly increasing in case of ties.
        for i in slots.indices.dropFirst() where slots[i] <= slots[i - 1] {
            slots[i] = slots[i - 1] + 0.001
        }
        withAnimation(.tidal) {
            for (item, slot) in zip(ordered, slots) { item.sortIndex = slot }
        }
    }

    private func mover(for bucket: Bucket) -> ((IndexSet, Int) -> Void)? {
        guard bucket.reorderable else { return nil }
        return { source, destination in move(in: bucket, from: source, to: destination) }
    }

    private func delete(_ ids: Set<PersistentIdentifier>) {
        if let selectedID, ids.contains(selectedID) { self.selectedID = nil }
        withAnimation(.tidal) {
            for id in ids {
                if let item = context.model(for: id) as? TodoItem { context.delete(item) }
            }
        }
    }

    private func addSection() {
        let name = sectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let group else { return }
        withAnimation(.tidal) { context.insert(TodoSection(name: name, group: group)) }
    }
}

// MARK: - Pieces

struct ListHeader: View {
    let title: String
    let symbol: String
    let tint: Color
    let subtitle: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(tint.gradient)
            Text(title)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .lineLimit(1)
            Spacer(minLength: 12)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.tidal, value: subtitle)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}

struct BucketHeader: View {
    let title: String
    var subtitle: String?
    var tint: Color?
    var count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(tint ?? .primary)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if count > 0 {
                Text("\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .contentTransition(.numericText())
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
    }
}

/// Dropping tasks on a section header moves them into that section.
struct SectionDropTarget: ViewModifier {
    let section: TodoSection?
    @Environment(\.modelContext) private var context
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        if let section {
            content
                .padding(.horizontal, 6)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor.opacity(isTargeted ? 0.18 : 0))
                }
                .dropDestination(for: String.self) { ids, _ in
                    let uuids = ids.compactMap(UUID.init(uuidString:))
                    let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate { uuids.contains($0.uuid) })
                    guard let items = try? context.fetch(descriptor), !items.isEmpty else { return false }
                    withAnimation(.tidal) {
                        for item in items {
                            item.group = section.group
                            item.section = section
                        }
                    }
                    return true
                } isTargeted: { targeted in
                    withAnimation(.tidal) { isTargeted = targeted }
                }
        } else {
            content
        }
    }
}

extension DueFormatter {
    @MainActor static let shared = DueFormatter()
}
