import Foundation
import SwiftData
import TidalCore

/// Demo content and stress-test data (Developer menu).
@MainActor
enum SampleData {
    nonisolated static let marker = "⟡sample"

    static func seed(in context: ModelContext) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        func day(_ n: Int, _ hour: Int? = nil) -> Date {
            let d = cal.date(byAdding: .day, value: n, to: today) ?? today
            guard let hour else { return d }
            return cal.date(bySettingHour: hour, minute: 0, second: 0, of: d) ?? d
        }

        let work = Project(name: "Work", color: .blue)
        let home = Project(name: "Home", color: .orange)
        let health = Project(name: "Health", color: .green)
        let launch = Project(name: "Product Launch", color: .violet, parent: work)
        work.isFavorite = true
        launch.viewMode = .board
        // Projects tint the whole app when opened: Work goes blue, Home orange, Health green.
        for p in [work, home, health, launch] { p.themeKey = ThemeStore.autoKey }
        for p in [work, home, health, launch] {
            p.sortIndex = Date.now.timeIntervalSinceReferenceDate
            context.insert(p)
        }

        let meetings = TaskSection(name: "Meetings", project: work)
        let deepWork = TaskSection(name: "Deep work", project: work)
        let todo = TaskSection(name: "To do", project: launch)
        let doing = TaskSection(name: "In progress", project: launch)
        let done = TaskSection(name: "Review", project: launch)
        [meetings, deepWork, todo, doing, done].enumerated().forEach { i, s in
            s.sortIndex = Double(i)
            context.insert(s)
        }

        func add(_ title: String, _ project: Project, section: TaskSection? = nil, due: Date? = nil,
                 time: Bool = false, p: Int = 4, every: String? = nil, notes: String = "") -> TaskItem {
            let t = TaskItem(title: title, project: project, section: section, dueDate: due, hasTime: time,
                             priority: p, recurrence: every.flatMap(RecurrenceRule.init))
            t.notes = notes.isEmpty ? marker : notes + "\n" + marker
            context.insert(t)
            return t
        }

        let review = add("Finish design review", work, section: deepWork, due: day(0), p: 1,
                         notes: "Check spacing, colours and empty states.")
        for (i, s) in ["Sidebar", "Task rows", "Board cards"].enumerated() {
            let sub = TaskItem(title: s, project: work, section: deepWork, parent: review)
            sub.notes = marker
            sub.isDone = i == 0
            sub.sortIndex = Double(i)
            context.insert(sub)
        }
        context.insert(TaskComment(text: "Remember to test **dark mode** too.", task: review))
        _ = add("Team standup", work, section: meetings, due: day(0, 9), time: true, p: 3, every: "every weekday")
        _ = add("1:1 with manager", work, section: meetings, due: day(2, 14), time: true, p: 2)
        _ = add("Reply to client email", work, due: day(-1), p: 2)
        _ = add("Draft launch blog post", launch, section: todo, due: day(3), p: 2)
        _ = add("Record demo video", launch, section: todo, due: day(5))
        _ = add("Landing page", launch, section: doing, p: 1)
        _ = add("Pricing copy", launch, section: done)
        _ = add("Call mom", home, due: day(0, 18), time: true, p: 1, every: "every sun")
        _ = add("Pay rent", home, due: day(4), p: 1, every: "every 1st")
        _ = add("Buy coffee beans", home, due: day(1))
        _ = add("Gym — legs", health, due: day(0, 7), time: true, every: "every mon and thu")
        _ = add("Book dentist", health, due: day(9))
        if let inbox = TidalStore.inbox(in: context) {
            _ = add("Read “Deep Work” chapter 3", inbox)
            _ = add("Plan weekend trip", inbox, due: day(3))
        }

        // A little completion history so Karma has something to show.
        for back in 1...9 {
            for _ in 0..<(3 + back % 4) {
                let log = CompletionLog(title: "Sample", taskUUID: nil)
                log.date = day(-back, 11)
                context.insert(log)
            }
        }
        try? context.save()
    }

    static func stress(count: Int, in context: ModelContext) {
        let project = Project(name: "Stress Test", color: .slate)
        context.insert(project)
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let base = Date.now.timeIntervalSinceReferenceDate
        for i in 0..<count {
            let t = TaskItem(title: "Sample task \(i + 1)", project: project,
                             dueDate: i % 3 == 0 ? nil : cal.date(byAdding: .day, value: i % 21 - 3, to: today),
                             priority: i % 7 == 0 ? i % 4 + 1 : 4)
            t.notes = marker
            t.sortIndex = base + Double(i)
            context.insert(t)
        }
        try? context.save()
    }

    static func remove(in context: ModelContext) {
        let marker = marker
        try? context.delete(model: TaskItem.self, where: #Predicate { $0.notes.contains(marker) })
        try? context.delete(model: CompletionLog.self, where: #Predicate { $0.title == "Sample" })
        try? context.save()
        // Remove the demo projects only if nothing of yours is left in them.
        let names = ["Work", "Home", "Health", "Product Launch", "Stress Test"]
        let projects = (try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { names.contains($0.name) }))) ?? []
        for project in projects where project.tasks.isEmpty && project.children.isEmpty {
            context.delete(project)
        }
        try? context.save()
    }
}
