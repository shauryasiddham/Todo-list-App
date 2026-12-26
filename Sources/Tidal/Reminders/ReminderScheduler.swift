import AppKit
import Observation
import SwiftData
import TidalCore
import UserNotifications

/// Keeps macOS notifications in step with your deadlines.
///
/// The rules are in `ReminderPlanner`; this class reads open tasks, hands the nearest moments
/// to the system (so they fire even when Tidal is closed), and handles Done, Snooze and clicks.
@MainActor
@Observable
final class ReminderScheduler: NSObject {
    static let shared = ReminderScheduler()

    enum Permission { case unknown, notAsked, allowed, denied }
    private(set) var permission: Permission = .unknown

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private weak var app: AppState?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private static let single = "tidal.single", group = "tidal.group"
    private static let snoozePrefix = "snooze."

    /// Notifications need a real .app bundle; asking from `swift run` would crash.
    private var center: UNUserNotificationCenter? {
        guard Bundle.main.bundleURL.pathExtension == "app", !Snapshot.isRequested else { return nil }
        return .current()
    }

    /// Call as early as possible, so a click on a notification that launches Tidal is delivered.
    func start(container: ModelContainer, app: AppState) {
        guard self.container == nil else { return }
        self.container = container
        self.app = app
        guard let center else { return }
        center.delegate = self
        let done = UNNotificationAction(identifier: "done", title: "Done")
        let snooze = UNNotificationAction(identifier: "snooze", title: "Snooze 1 Hour")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.single, actions: [done, snooze], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.group, actions: [], intentIdentifiers: []),
        ])
        // Every edit, completion, deletion, undo and import ends in a save.
        for name in [ModelContext.didSave, Notification.Name.NSCalendarDayChanged, NSApplication.didBecomeActiveNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { ReminderScheduler.shared.refreshSoon() }
            })
        }
        refreshSoon()
    }

    // MARK: Permission

    /// The first time a task gets a due date is when reminders start to matter, so ask then.
    func dateWasSet() {
        refreshSoon()
        guard Prefs.remindersEnabled, permission == .notAsked else { return }
        requestPermission()
    }

    func requestPermission() {
        guard let center else { return }
        Task {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            await refresh()
        }
    }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Scheduling

    /// Collects bursts of edits into one update.
    func refreshSoon() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    func refresh() async {
        guard let center, let context = container?.mainContext else { return }
        permission = switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }

        let hidden = app?.hiddenTasks ?? []
        let open = ((try? context.fetch(FetchDescriptor<TaskItem>(predicate: #Predicate { !$0.isDone }))) ?? [])
            .filter { !hidden.contains($0.uuid) && $0.project?.isArchived != true }
        let existing = await center.pendingNotificationRequests()

        // A snoozed reminder goes away with its task.
        let alive = Set(open.map(\.uuid.uuidString))
        let staleSnoozes = existing.map(\.identifier).filter {
            $0.hasPrefix(Self.snoozePrefix) && !alive.contains(String($0.dropFirst(Self.snoozePrefix.count)))
        }
        center.removePendingNotificationRequests(withIdentifiers: staleSnoozes)

        var plan: [PlannedReminder] = []
        if Prefs.remindersEnabled, permission == .allowed {
            let tasks = open.compactMap { task in
                task.dueDate.map {
                    ReminderTask(id: task.uuid, title: task.title.isEmpty ? "Untitled" : task.title, due: $0,
                                 hasTime: task.hasTime, priority: task.priority, choice: task.reminder,
                                 project: task.project.flatMap { $0.isInbox ? nil : $0.name })
                }
            }
            plan = ReminderPlanner(eveningHour: Prefs.eveningHourValue, morningHour: Prefs.morningHourValue)
                .plan(tasks, now: .now)
        }

        let wanted = Set(plan.map(\.key))
        let old = existing.filter { $0.identifier.hasPrefix("tidal.") }
        center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { !wanted.contains($0) })
        let current = Dictionary(old.map { ($0.identifier, $0.content) }, uniquingKeysWith: { a, _ in a })

        for reminder in plan {
            let ids = reminder.taskIDs.map(\.uuidString)
            if let c = current[reminder.key], c.title == reminder.title, c.body == reminder.body,
               c.userInfo["tasks"] as? [String] == ids { continue }
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            content.categoryIdentifier = ids.count == 1 ? Self.single : Self.group
            content.userInfo = ["tasks": ids]
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireAt)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.key, content: content, trigger: trigger))
        }
    }

    // MARK: Responding

    fileprivate func respond(action: String, tasks ids: [String], title: String, body: String) {
        guard let context = container?.mainContext else { return }
        let task = TaskOps.tasks(for: ids, in: context).first
        switch action {
        case "done":
            guard let task, !task.isDone else { return }
            app?.completeNow(task, in: context)
            try? context.save()
        case "snooze":
            guard let id = ids.first, let center else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.categoryIdentifier = Self.single
            content.userInfo = ["tasks": [id]]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.snoozePrefix + id, content: content, trigger: trigger))
        case UNNotificationDefaultActionIdentifier:
            NSApp.activate()
            // With the window closed, ask macOS to reopen it, as clicking the Dock icon does.
            if !NSApp.windows.contains(where: { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }) {
                NSWorkspace.shared.open(Bundle.main.bundleURL)
            }
            if ids.count == 1, let task {
                app?.reveal(task)
            } else {
                app?.go(.today)
            }
        default:
            break
        }
    }
}

extension ReminderScheduler: UNUserNotificationCenterDelegate {
    /// Show reminders even while Tidal is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        let ids = content.userInfo["tasks"] as? [String] ?? []
        let (action, title, body) = (response.actionIdentifier, content.title, content.body)
        await MainActor.run {
            ReminderScheduler.shared.respond(action: action, tasks: ids, title: title, body: body)
        }
    }
}
