import Foundation
import Observation
import SwiftData
import SwiftUI
import TidalCore

enum Destination: Hashable {
    case inbox, today, upcoming, completed, archived, progress, settings
    case project(PersistentIdentifier)

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .completed: "Completed"
        case .archived: "Archive"
        case .progress: "Progress"
        case .settings: "Settings"
        case .project: "Project"
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray.fill"
        case .today: "calendar.circle.fill"
        case .upcoming: "calendar"
        case .completed: "checkmark.circle.fill"
        case .archived: "archivebox.fill"
        case .progress: "flame.fill"
        case .settings: "gearshape.fill"
        case .project: "number"
        }
    }

    /// The lighter version used in the sidebar.
    var outline: String {
        switch self {
        case .inbox: "tray"
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .completed: "checkmark.circle"
        case .archived: "archivebox"
        case .progress: "flame"
        case .settings: "gearshape"
        case .project: "number"
        }
    }

    var tint: Color {
        switch self {
        case .inbox: CodableColor(hex: 0x3B82F6).color
        case .today: CodableColor(hex: 0x22C55E).color
        case .upcoming: CodableColor(hex: 0x8B5CF6).color
        case .completed: CodableColor(hex: 0xF59E0B).color
        case .project, .archived, .progress, .settings: .secondary
        }
    }
}

/// UI state shared across the window, menus and sheets.
@MainActor
@Observable
final class AppState {
    var destination: Destination = .today
    /// The sample in the Design tab: it reacts to the pointer but changes nothing.
    var isPreview = false

    // Sheets & overlays
    var showQuickAdd = false
    var showSearch = false
    var detailTaskID: PersistentIdentifier?
    /// A task to open as soon as its page is in place. Opened in the same moment as the page
    /// changes, a card would be marked open but stay drawn closed.
    private(set) var revealingTaskID: PersistentIdentifier?
    var showProjectEditor = false
    var editingProject: Project?
    var newProjectParent: Project?
    var showGoalCelebration = false
    var showTemplates = false

    /// The task under the pointer; keyboard shortcuts (1–4, t, m, e, space, ⌫) act on it.
    var hoveredTaskID: PersistentIdentifier?

    /// The task picked with the arrow keys.
    var selectedTaskID: PersistentIdentifier?
    /// Tasks on screen, top to bottom: what the arrow keys walk through.
    var visibleTaskIDs: [PersistentIdentifier] = []
    /// Where the page's input adds tasks, when a section or day was picked.
    var composerSection: PersistentIdentifier?
    var composerDay: Date?
    /// A new section waiting for its name.
    var renamingSectionID: PersistentIdentifier?
    var showSidebar = true
    var projectToDelete: Project?

    /// Deleted tasks stay recoverable for a few seconds: hidden now, removed when the message goes.
    private(set) var hiddenTasks: Set<UUID> = []
    private(set) var toast: Toast?
    @ObservationIgnored private var toastTimer: Task<Void, Never>?

    struct Toast: Equatable {
        let id = UUID()
        let message: String
        let undo: (() -> Void)?
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
    }

    /// Bumped to put the cursor in the page's input (⌘N).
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

    // MARK: Getting around

    func go(_ destination: Destination) {
        withAnimation(.tidal) { detailTaskID = nil }
        revealingTaskID = nil
        selectedTaskID = nil
        hoveredTaskID = nil
        composerSection = nil
        composerDay = nil
        self.destination = destination
    }

    func open(_ task: TaskItem) {
        guard !isPreview else { return }
        let id = task.persistentModelID
        withAnimation(.tidal) { detailTaskID = detailTaskID == id ? nil : id }
    }

    func closeTask() {
        withAnimation(.tidal) { detailTaskID = nil }
    }

    /// Closes and deselects tasks that are about to be folded away.
    func letGo(of tasks: [TaskItem]) {
        let ids = Set(tasks.map(\.persistentModelID))
        if let id = detailTaskID, ids.contains(id) { closeTask() }
        if let id = selectedTaskID, ids.contains(id) { selectedTaskID = nil }
        if let id = hoveredTaskID, ids.contains(id) { hoveredTaskID = nil }
    }

    /// Shows a task from outside its list, e.g. from a notification.
    func reveal(_ task: TaskItem) {
        if let project = task.project {
            go(project.isInbox ? .inbox : .project(project.persistentModelID))
        }
        // Inside a closed section there would be no card to open.
        if let section = task.section, section.isCollapsed { section.isCollapsed = false }
        revealingTaskID = task.persistentModelID
    }

    func finishRevealing(_ id: PersistentIdentifier) {
        guard revealingTaskID == id else { return }
        revealingTaskID = nil
        withAnimation(.tidal) { detailTaskID = id }
    }

    /// Puts the cursor in the page's input, or opens a small one where there isn't any.
    func startAdding() {
        switch destination {
        case .completed, .archived, .progress, .settings: showQuickAdd = true
        default:
            composerSection = nil
            inlineComposerTick += 1
        }
    }

    func isVisible(_ task: TaskItem) -> Bool { !hiddenTasks.contains(task.uuid) }

    // MARK: Messages

    func say(_ message: String, undo: (() -> Void)? = nil) {
        toastTimer?.cancel()
        withAnimation(.tidalPop) { toast = Toast(message: message, undo: undo) }
        toastTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.dismissToast()
        }
    }

    func dismissToast() {
        withAnimation(.tidalPop) { toast = nil }
    }

    func undoToast() {
        let undo = toast?.undo
        dismissToast()
        undo?()
    }

    // MARK: Deleting

    func delete(_ task: TaskItem, in context: ModelContext) {
        let id = task.uuid
        if detailTaskID == task.persistentModelID { detailTaskID = nil }
        if hoveredTaskID == task.persistentModelID { hoveredTaskID = nil }
        if selectedTaskID == task.persistentModelID { selectedTaskID = nil }
        withAnimation(.tidal) { _ = hiddenTasks.insert(id) }
        say("Deleted.") { [weak self] in
            withAnimation(.tidal) { _ = self?.hiddenTasks.remove(id) }
            ReminderScheduler.shared.refreshSoon()
        }
        ReminderScheduler.shared.refreshSoon()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            self?.removeHidden([id], in: context)
        }
    }

    /// Really deletes; called when the undo window closes and before quitting.
    func removeHidden(_ ids: Set<UUID>? = nil, in context: ModelContext) {
        let doomed = (ids ?? hiddenTasks).intersection(hiddenTasks)
        guard !doomed.isEmpty else { return }
        for task in TaskOps.tasks(for: doomed.map(\.uuidString), in: context) { context.delete(task) }
        try? context.save()
        hiddenTasks.subtract(doomed)
    }

    // MARK: Completing

    /// Completes without the undo pause: used by the Done button on a notification.
    func completeNow(_ task: TaskItem, in context: ModelContext) {
        if task.recurrence != nil {
            toggle(task, in: context)
        } else {
            timers[task.uuid]?.cancel()
            finish(task, in: context)
        }
    }

    /// Todoist behaviour: a repeating task jumps to its next date; a normal task lingers
    /// briefly (click again to undo), then moves to Completed.
    func toggle(_ task: TaskItem, in context: ModelContext) {
        guard !isPreview else { return }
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
            dismissToast()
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
            let previous = task.dueDate
            withAnimation(.tidal) { task.dueDate = next }
            if detailTaskID == task.persistentModelID { closeTask() }
            log(task, in: context)
            say("Done. Next: \(DueFormatter.shared.dayLabel(for: next)).") { [weak self] in
                withAnimation(.tidal) { task.dueDate = previous }
                self?.removeLatestLog(for: id, in: context)
            }
            return
        }

        if detailTaskID == task.persistentModelID { closeTask() }
        say("Done.") { [weak self] in
            guard let self else { return }
            if task.isDone || self.pendingCompletion.contains(id) { self.toggle(task, in: context) }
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
        if selectedTaskID == task.persistentModelID { selectNeighbour(of: task.persistentModelID) }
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

    /// Keeps the keyboard's place when the selected task leaves the list.
    private func selectNeighbour(of id: PersistentIdentifier) {
        guard let i = visibleTaskIDs.firstIndex(of: id) else { selectedTaskID = nil; return }
        let rest = visibleTaskIDs.filter { $0 != id }
        selectedTaskID = rest.isEmpty ? nil : rest[min(i, rest.count - 1)]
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
        guard UserDefaults.standard.object(forKey: Prefs.karmaEnabled) as? Bool ?? true else { return }
        let start = Calendar.current.startOfDay(for: .now)
        let descriptor = FetchDescriptor<CompletionLog>(predicate: #Predicate { $0.date >= start })
        let count = (try? context.fetchCount(descriptor)) ?? 0
        if count == Prefs.dailyGoalValue {
            if let undo = toast?.undo { say("Done. That’s today’s goal.", undo: undo) }
            if Prefs.celebrateGoalEnabled { showGoalCelebration = true }
        }
    }
}
