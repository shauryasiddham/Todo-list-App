import Foundation
import Observation
import SwiftUI
import TidalCore

/// Whether a group is closed, and how to change that.
struct Fold {
    let isClosed: Bool
    let toggle: () -> Void
}

/// Remembers which groups are closed. Project sections keep theirs in the database instead.
@MainActor
@Observable
final class FoldStore {
    private var closed: Set<String>

    private static let key = "closedGroups"

    init() {
        let saved = Snapshot.isRequested ? [] : UserDefaults.standard.stringArray(forKey: Self.key) ?? []
        closed = FoldKeys.pruned(Set(saved), today: .now)
    }

    func isClosed(_ key: String) -> Bool { closed.contains(key) }

    func open(_ key: String) {
        guard closed.contains(key) else { return }
        withAnimation(.tidal) { _ = closed.remove(key) }
        save()
    }

    func close(_ key: String) {
        guard !closed.contains(key) else { return }
        withAnimation(.tidal) { _ = closed.insert(key) }
        save()
    }

    /// The arrow for a group that holds `tasks`.
    func fold(_ key: String, hiding tasks: [TaskItem], in app: AppState) -> Fold {
        Fold(isClosed: isClosed(key)) { [self] in
            if isClosed(key) {
                open(key)
            } else {
                app.letGo(of: tasks)
                close(key)
            }
        }
    }

    private func save() {
        guard !Snapshot.isRequested else { return }
        UserDefaults.standard.set(closed.sorted(), forKey: Self.key)
    }
}

/// Points right when its group is closed and down when it's open.
struct FoldArrow: View {
    let name: String
    let fold: Fold

    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        Button(action: fold.toggle) {
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? p.text : p.quiet)
                .rotationEffect(.degrees(fold.isClosed ? 0 : 90))
                .frame(width: 13)
                // Easier to hit than it looks.
                .contentShape(Rectangle().inset(by: -7))
        }
        .buttonStyle(.plain)
        .modifier(SnapshotMark(name: "arrow " + name))
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help(fold.isClosed ? "Show tasks" : "Hide tasks")
        .accessibilityLabel(name)
        .accessibilityValue(fold.isClosed ? "closed" : "open")
    }
}

/// How many tasks a closed group holds, where counts are otherwise off.
struct FoldedCount: View {
    let count: Int
    @Environment(\.palette) private var p

    var body: some View {
        if !p.design.showCount {
            Text("\(count)")
                .font(p.body(13))
                .monospacedDigit()
                .foregroundStyle(p.quiet)
                .transition(.opacity)
                .accessibilityLabel(count == 1 ? "1 task" : "\(count) tasks")
        }
    }
}
