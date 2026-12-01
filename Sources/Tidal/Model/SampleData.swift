import Foundation
import SwiftData

/// Stress-test data for checking scrolling smoothness and memory with lots of tasks.
enum SampleData {
    static let marker = "⟡sample"

    static func seed(count: Int, in context: ModelContext) {
        let verbs = ["Review", "Write", "Call", "Plan", "Buy", "Fix", "Clean", "Read", "Email", "Book", "Draft", "Ship"]
        let nouns = ["the report", "mom", "groceries", "the bike", "slides", "taxes", "the kitchen", "chapter 4",
                     "flights", "the newsletter", "design review", "dentist"]

        var groups = (try? context.fetch(FetchDescriptor<TodoGroup>())) ?? []
        if groups.isEmpty {
            let seeds: [(String, GroupColor, String)] = [
                ("Work", .blue, "briefcase.fill"),
                ("Personal", .orange, "house.fill"),
                ("Health", .green, "heart.fill"),
            ]
            for (name, color, symbol) in seeds {
                let g = TodoGroup(name: name, color: color, symbol: symbol)
                context.insert(g)
                groups.append(g)
            }
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let base = Date.now.timeIntervalSinceReferenceDate

        for i in 0..<count {
            let title = "\(verbs[i % verbs.count]) \(nouns[(i / verbs.count) % nouns.count])"
            let item = TodoItem(title: title, notes: marker)
            item.sortIndex = base + Double(i)
            if i % 3 != 0 {
                item.dueDate = calendar.date(byAdding: .day, value: (i % 21) - 3, to: today)
            }
            if i % 4 != 0 { item.group = groups[i % groups.count] }
            item.priority = i % 7 == 0 ? (i % 3) + 1 : 0
            if i % 9 == 0 {
                item.isDone = true
                item.completedAt = .now
            }
            context.insert(item)
        }
        try? context.save()
    }

    static func removeSamples(in context: ModelContext) {
        let marker = marker
        try? context.delete(model: TodoItem.self, where: #Predicate { $0.notes == marker })
        try? context.save()
    }
}
