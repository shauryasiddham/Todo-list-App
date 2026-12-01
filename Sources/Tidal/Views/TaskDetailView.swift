import SwiftData
import SwiftUI

/// The inspector: everything about one task.
struct TaskDetailView: View {
    @Bindable var item: TodoItem
    let onDelete: () -> Void

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Query(sort: \TodoGroup.sortIndex) private var groups: [TodoGroup]

    var body: some View {
        Form {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    CheckCircle(checked: app.isChecked(item), priority: item.priority) {
                        app.toggle(item)
                    }
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                    TextField("Title", text: $item.title, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .textFieldStyle(.plain)
                        .lineLimit(1...4)
                }
            }

            Section("Notes") {
                TextEditor(text: $item.notes)
                    .font(.body)
                    .frame(minHeight: 110)
                    .scrollContentBackground(.hidden)
            }

            Section("When") {
                Toggle("Date", isOn: hasDate.animation(.tidal))
                if item.dueDate != nil {
                    DatePicker("Day", selection: dueDate, displayedComponents: .date)
                    Toggle("Time", isOn: hasTime.animation(.tidal))
                    if item.hasTime {
                        DatePicker("Time", selection: dueDate, displayedComponents: .hourAndMinute)
                    }
                }
            }

            Section("Organise") {
                Picker("Group", selection: groupID) {
                    Label("Inbox", systemImage: "tray").tag(PersistentIdentifier?.none)
                    ForEach(groups) { group in
                        Label(group.name, systemImage: group.symbol)
                            .tag(PersistentIdentifier?.some(group.persistentModelID))
                    }
                }

                if let group = item.group, !group.sections.isEmpty {
                    Picker("Section", selection: sectionID) {
                        Text("None").tag(UUID?.none)
                        ForEach(group.sortedSections) { section in
                            Text(section.name).tag(UUID?.some(section.uuid))
                        }
                    }
                }

                Picker("Priority", selection: $item.priority.animation(.tidal)) {
                    Text("None").tag(0)
                    Text("High").tag(1)
                    Text("Medium").tag(2)
                    Text("Low").tag(3)
                }
            }

            Section {
                LabeledContent("Created", value: item.createdAt.formatted(date: .abbreviated, time: .shortened))
                if let completed = item.completedAt {
                    LabeledContent("Completed", value: completed.formatted(date: .abbreviated, time: .shortened))
                }
                Button("Delete Task", role: .destructive, action: onDelete)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Bindings

    private var hasDate: Binding<Bool> {
        Binding(
            get: { item.dueDate != nil },
            set: { on in
                if on {
                    item.dueDate = Calendar.current.startOfDay(for: .now)
                } else {
                    item.dueDate = nil
                    item.hasTime = false
                }
            }
        )
    }

    private var hasTime: Binding<Bool> {
        Binding(
            get: { item.hasTime },
            set: { on in
                guard let due = item.dueDate else { return }
                let calendar = Calendar.current
                if on {
                    // Default to the next whole hour.
                    let hour = min(calendar.component(.hour, from: .now) + 1, 23)
                    item.dueDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: due)
                } else {
                    item.dueDate = calendar.startOfDay(for: due)
                }
                item.hasTime = on
            }
        )
    }

    private var dueDate: Binding<Date> {
        Binding(
            get: { item.dueDate ?? .now },
            set: { newValue in
                item.dueDate = item.hasTime ? newValue : Calendar.current.startOfDay(for: newValue)
            }
        )
    }

    private var groupID: Binding<PersistentIdentifier?> {
        Binding(
            get: { item.group?.persistentModelID },
            set: { id in
                let group = id.flatMap { context.model(for: $0) as? TodoGroup }
                withAnimation(.tidal) {
                    item.group = group
                    item.section = nil
                }
            }
        )
    }

    private var sectionID: Binding<UUID?> {
        Binding(
            get: { item.section?.uuid },
            set: { id in
                item.section = item.group?.sections.first { $0.uuid == id }
            }
        )
    }
}
