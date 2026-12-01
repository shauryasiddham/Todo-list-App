import Foundation
import Observation
import SwiftData
import SwiftUI

/// UI state shared by the window and the menu bar commands.
@MainActor
@Observable
final class AppState {
    var selection: SidebarItem? = .smart(.today)
    var showInspector = false
    var showNewGroup = false
    /// Bumped by ⌘N; the quick-add bar focuses itself when it changes.
    var quickAddFocusTick = 0

    /// Tasks that have been checked but are still visible for the undo window.
    var pendingCompletion: Set<UUID> = []
    @ObservationIgnored private var pendingTimers: [UUID: Task<Void, Never>] = [:]

    func isChecked(_ item: TodoItem) -> Bool {
        item.isDone || pendingCompletion.contains(item.uuid)
    }

    /// Checking a task fills the circle at once, then lets it glide away after a short
    /// pause. Clicking again during the pause cancels. Unchecking is immediate.
    func toggle(_ item: TodoItem) {
        let id = item.uuid

        if item.isDone {
            withAnimation(.tidal) {
                item.isDone = false
                item.completedAt = nil
            }
            return
        }

        if pendingCompletion.contains(id) {
            pendingTimers[id]?.cancel()
            pendingTimers[id] = nil
            withAnimation(.tidalPop) { _ = pendingCompletion.remove(id) }
            return
        }

        withAnimation(.tidalPop) { _ = pendingCompletion.insert(id) }
        let delay = Prefs.completionDelaySeconds
        pendingTimers[id] = Task { [weak self, weak item] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let item else { return }
            withAnimation(.tidal) {
                item.isDone = true
                item.completedAt = .now
                self.pendingCompletion.remove(id)
            }
            self.pendingTimers[id] = nil
        }
    }

    /// Finishes any pending completions right away (e.g. when switching lists).
    func flushPending(in context: ModelContext) {
        guard !pendingCompletion.isEmpty else { return }
        let ids = pendingCompletion
        for (_, timer) in pendingTimers { timer.cancel() }
        pendingTimers.removeAll()
        pendingCompletion.removeAll()
        let descriptor = FetchDescriptor<TodoItem>(predicate: #Predicate { ids.contains($0.uuid) })
        for item in (try? context.fetch(descriptor)) ?? [] {
            item.isDone = true
            item.completedAt = .now
        }
    }
}
