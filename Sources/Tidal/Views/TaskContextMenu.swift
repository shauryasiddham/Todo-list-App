import SwiftData
import SwiftUI

/// Right-click menu for one or more selected tasks.
struct TaskContextMenu: View {
    let ids: Set<PersistentIdentifier>
    let items: [TodoItem]
    let groups: [TodoGroup]
    let today: Date
    let onDelete: (Set<PersistentIdentifier>) -> Void

    @Environment(AppState.self) private var app

    private var targets: [TodoItem] { items.filter { ids.contains($0.persistentModelID) } }

    var body: some View {
        let targets = self.targets
        if !targets.isEmpty {
            let allDone = targets.allSatisfy(\.isDone)
            Button(allDone ? "Mark as Not Done" : "Complete") {
                for item in targets { app.toggle(item) }
            }

            Divider()

            Menu("When") {
                Button("Today") { schedule(targets, days: 0) }
                Button("Tomorrow") { schedule(targets, days: 1) }
                Button("This Weekend") { schedule(targets, date: weekend) }
                Button("Next Week") { schedule(targets, date: nextMonday) }
                Divider()
                Button("Remove Date") { schedule(targets, date: nil) }
            }

            Menu("Priority") {
                ForEach([1, 2, 3, 0], id: \.self) { p in
                    Button {
                        withAnimation(.tidal) { for item in targets { item.priority = p } }
                    } label: {
                        Label(Priority.title(p), systemImage: p == 0 ? "flag.slash" : "flag.fill")
                    }
                }
            }

            Menu("Move To") {
                Button {
                    move(targets, to: nil)
                } label: {
                    Label("Inbox", systemImage: "tray")
                }
                if !groups.isEmpty { Divider() }
                ForEach(groups) { group in
                    Button {
                        move(targets, to: group)
                    } label: {
                        Label(group.name, systemImage: group.symbol)
                    }
                }
            }

            Divider()

            Button("Delete", role: .destructive) { onDelete(ids) }
        }
    }

    private var weekend: Date {
        let calendar = Calendar.current
        let wd = calendar.component(.weekday, from: today)
        if wd == 7 || wd == 1 { return today }
        return calendar.date(byAdding: .day, value: 7 - wd, to: today) ?? today
    }

    private var nextMonday: Date {
        let calendar = Calendar.current
        let wd = calendar.component(.weekday, from: today)
        let delta = (2 - wd + 7) % 7
        return calendar.date(byAdding: .day, value: delta == 0 ? 7 : delta, to: today) ?? today
    }

    private func schedule(_ targets: [TodoItem], days: Int) {
        schedule(targets, date: Calendar.current.date(byAdding: .day, value: days, to: today))
    }

    private func schedule(_ targets: [TodoItem], date: Date?) {
        withAnimation(.tidal) {
            for item in targets {
                item.dueDate = date
                item.hasTime = false
            }
        }
    }

    private func move(_ targets: [TodoItem], to group: TodoGroup?) {
        withAnimation(.tidal) {
            for item in targets where item.group != group {
                item.group = group
                item.section = nil
            }
        }
    }
}
