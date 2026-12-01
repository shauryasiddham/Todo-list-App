import Foundation
import Observation
import SwiftData
import SwiftUI
import TidalCore

enum Destination: Hashable {
    case inbox, today, upcoming, completed
    case project(PersistentIdentifier)

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .completed: "Completed"
        case .project: "Project"
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray.fill"
        case .today: "calendar.circle.fill"
        case .upcoming: "calendar"
        case .completed: "checkmark.circle.fill"
        case .project: "number"
        }
    }

    var tint: Color {
        switch self {
        case .inbox: CodableColor(hex: 0x3B82F6).color
        case .today: CodableColor(hex: 0x22C55E).color
        case .upcoming: CodableColor(hex: 0x8B5CF6).color
        case .completed: CodableColor(hex: 0xF59E0B).color
        case .project: .secondary
        }
    }
}

/// UI state shared across the window, menus and sheets.
@MainActor
@Observable
final class AppState {
    var destination: Destination = .today

    // Sheets & overlays
    var showQuickAdd = false
    var showSearch = false
    var detailTaskID: PersistentIdentifier?
    var showProjectEditor = false
    var editingProject: Project?
    var newProjectParent: Project?
    var showGoalCelebration = false
    var showProductivity = false
    var showTemplates = false

    /// The task under the pointer; keyboard shortcuts (1–4, t, m, e, space, ⌫) act on it.
    var hoveredTaskID: PersistentIdentifier?

    /// Bumped to make the inline composer in the current list open (⌘N in a list).
    var inlineComposerTick = 0

    /// Checked tasks still visible during their undo window.
    var pendingCompletion: Set<UUID> = []
    /// Confetti trigger per task; bumping the number replays the burst.
    var bursts: [UUID: Int] = [:]
    @ObservationIgnored private var timers: [UUID: Task<Void, Never>] = [:]

    func isChecked(_ task: TaskItem) -> Bool {
        task.isDone || pendingCompletion.contains(task.uuid)
    }

    func openProjectEditor(_ project: Project? = nil, parent: Project? = nil) {
        editingProject = project
        newProjectParent = parent
        showProjectEditor = true
    }

    // MARK: Completing

    /// Todoist behaviour: a repeating task jumps to its next date; a normal task lingers
    /// briefly (click again to undo), then moves to Completed.
    func toggle(_ task: TaskItem, in context: ModelContext) {
        let id = task.uuid

        if task.isDone {
            withAnimation(.tidal) {
                task.isDone = false
                task.completedAt = nil
            }
            removeLatestLog(for: id, in: context)
            return
        }

        if pendingCompletion.contains(id) {
            timers[id]?.cancel()
            timers[id] = nil
            withAnimation(.tidalPop) { _ = pendingCompletion.remove(id) }
            return
        }

        Feedback.completed()
        bursts[id, default: 0] += 1

        if let rule = task.recurrence {
            let base = task.dueDate ?? Calendar.current.startOfDay(for: .now)
            var next = rule.nextOccurrence(after: base, calendar: .current)
            // Catch up if the task was long overdue.
            let today = Calendar.current.startOfDay(for: .now)
            while next < today { next = rule.nextOccurrence(after: next, calendar: .current) }
            withAnimation(.tidal) { task.dueDate = next }
            log(task, in: context)
            return
        }

        withAnimation(.tidalPop) { _ = pendingCompletion.insert(id) }
        let delay = Prefs.completionDelaySeconds
        timers[id] = Task { [weak self, weak task] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let task else { return }
            self.finish(task, in: context)
        }
    }

    private func finish(_ task: TaskItem, in context: ModelContext) {
        withAnimation(.tidal) {
            task.isDone = true
            task.completedAt = .now
            for sub in task.subtasks where !sub.isDone {
                sub.isDone = true
                sub.completedAt = .now
            }
            pendingCompletion.remove(task.uuid)
        }
        timers[task.uuid] = nil
        log(task, in: context)
    }

    /// Completes anything still lingering, e.g. when switching lists.
    func flushPending(in context: ModelContext) {
        guard !pendingCompletion.isEmpty else { return }
        let ids = pendingCompletion
        for (_, timer) in timers { timer.cancel() }
        timers.removeAll()
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { ids.contains($0.uuid) })
        for task in (try? context.fetch(descriptor)) ?? [] {
            finish(task, in: context)
        }
        pendingCompletion.removeAll()
    }

    // MARK: Karma log

    private func log(_ task: TaskItem, in context: ModelContext) {
        context.insert(CompletionLog(title: task.title, taskUUID: task.uuid))
        checkDailyGoal(in: context)
    }

    private func removeLatestLog(for id: UUID, in context: ModelContext) {
        var descriptor = FetchDescriptor<CompletionLog>(
            predicate: #Predicate { $0.taskUUID == id },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        if let last = try? context.fetch(descriptor).first { context.delete(last) }
    }

    private func checkDailyGoal(in context: ModelContext) {
        guard UserDefaults.standard.object(forKey: Prefs.karmaEnabled) as? Bool ?? true,
              Prefs.celebrateGoalEnabled else { return }
        let start = Calendar.current.startOfDay(for: .now)
        let descriptor = FetchDescriptor<CompletionLog>(predicate: #Predicate { $0.date >= start })
        let count = (try? context.fetchCount(descriptor)) ?? 0
        if count == Prefs.dailyGoalValue {
            showGoalCelebration = true
        }
    }
}
