import Foundation
import SwiftData
import TidalCore

struct TemplateTask: Hashable {
    var title: String
    var notes: String = ""
    var priority: Int = 4
    var recurrence: String?
    var subtasks: [String] = []
}

struct TemplateSection: Hashable {
    var name: String
    var tasks: [TemplateTask]
}

struct ProjectTemplate: Identifiable, Hashable {
    enum Category: String, CaseIterable, Identifiable {
        case fitness = "Fitness"
        case school = "School"
        case learning = "Learning"
        case life = "Life"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .fitness: "figure.run"
            case .school: "graduationcap.fill"
            case .learning: "brain.head.profile"
            case .life: "house.fill"
            }
        }
    }

    let id: String
    var name: String
    var category: Category
    var symbol: String
    var color: ProjectColor
    var summary: String
    var viewMode: ViewMode = .list
    /// Tasks not in any section.
    var looseTasks: [TemplateTask] = []
    var sections: [TemplateSection]

    var taskCount: Int { looseTasks.count + sections.reduce(0) { $0 + $1.tasks.count } }
}

// Short builders keep the library readable.
private func t(_ title: String, _ notes: String = "", p: Int = 4, every: String? = nil, sub: [String] = []) -> TemplateTask {
    TemplateTask(title: title, notes: notes, priority: p, recurrence: every, subtasks: sub)
}

private func s(_ name: String, _ tasks: [TemplateTask]) -> TemplateSection {
    TemplateSection(name: name, tasks: tasks)
}

enum TemplateLibrary {
    static let all: [ProjectTemplate] = [
        // MARK: Fitness
        ProjectTemplate(
            id: "workout-ppl", name: "Workout: Push / Pull / Legs", category: .fitness,
            symbol: "dumbbell.fill", color: .red,
            summary: "A classic 3-day split that repeats every week, with every exercise as a checklist.",
            sections: [
                s("Push", [t("Push day", "Chest, shoulders, triceps. Warm up 5–10 min.", p: 2, every: "every mon", sub: ["Bench press 4×8", "Overhead press 3×10", "Incline dumbbell press 3×10",
                              "Lateral raises 3×15", "Tricep dips 3×12"])]),
                s("Pull", [t("Pull day", "Back and biceps.", p: 2, every: "every wed", sub: ["Deadlift 3×5", "Pull-ups 4×max", "Barbell row 3×10", "Face pulls 3×15", "Bicep curls 3×12"])]),
                s("Legs", [t("Leg day", "Don’t skip it.", p: 2, every: "every fri", sub: ["Squat 4×8", "Romanian deadlift 3×10", "Lunges 3×12 each", "Leg press 3×12", "Calf raises 4×15"])]),
                s("Recovery", [t("Stretch & mobility 15 min", every: "every day"),
                               t("Log weights and progress", every: "every sun"),
                               t("Drink 2–3 L of water", every: "every day")]),
            ]),
        ProjectTemplate(
            id: "run-5k", name: "Couch to 5K", category: .fitness,
            symbol: "figure.run", color: .orange,
            summary: "Three runs a week, building from walk/run intervals to a full 5K.",
            sections: [
                s("Weeks 1–3", [t("Run: 60s jog / 90s walk ×8", every: "every mon and wed and fri"),
                                t("Buy proper running shoes", p: 2)]),
                s("Weeks 4–6", [t("Run: 5 min jog / 3 min walk ×3"), t("Run: 20 min continuous")]),
                s("Weeks 7–9", [t("Run: 25 min continuous"), t("Run: 28 min continuous"),
                                t("Race day: 5K!", "You’ve got this.", p: 1)]),
            ]),

        // MARK: School
        ProjectTemplate(
            id: "homework", name: "Homework Tracker", category: .school,
            symbol: "backpack.fill", color: .blue,
            summary: "A board with a column per subject. Drag cards along as you finish them.",
            viewMode: .board,
            sections: [
                s("Maths", [t("Problem set", p: 2, sub: ["Read the chapter", "Do the exercises", "Check answers"])]),
                s("English", [t("Reading response"), t("Vocabulary list")]),
                s("Science", [t("Lab report", p: 2, sub: ["Method", "Results", "Discussion"])]),
                s("History", [t("Essay notes")]),
                s("Done", []),
            ]),
        ProjectTemplate(
            id: "exam-prep", name: "Exam Prep", category: .school,
            symbol: "pencil.and.list.clipboard", color: .indigo,
            summary: "From the syllabus to exam day, with spaced revision built in.",
            sections: [
                s("Plan", [t("List every topic on the syllabus", p: 1), t("Collect past papers"),
                           t("Make a revision timetable", p: 2)]),
                s("Revise", [t("Summarise one topic", every: "every weekday"),
                             t("Flashcards review 20 min", every: "every day"),
                             t("Do one past paper under timed conditions", every: "every sat")]),
                s("Exam week", [t("Pack pens, calculator, ID", p: 1), t("Sleep 8 hours the night before"),
                                t("Light review only — no cramming")]),
            ]),
        ProjectTemplate(
            id: "essay", name: "Essay / Research Paper", category: .school,
            symbol: "doc.text.fill", color: .violet,
            summary: "Research, outline, draft, edit — every step of a strong paper.",
            sections: [
                s("Research", [t("Understand the question / rubric", p: 1), t("Find 5–8 sources"),
                               t("Take notes with citations")]),
                s("Write", [t("Thesis statement", p: 2), t("Outline", sub: ["Introduction", "Body paragraphs", "Conclusion"]),
                            t("First draft")]),
                s("Polish", [t("Edit for argument and flow"), t("Proofread"), t("Format references"),
                             t("Submit", p: 1)]),
            ]),

        // MARK: Learning
        ProjectTemplate(
            id: "learn-skill", name: "Learn a New Skill", category: .learning,
            symbol: "lightbulb.fill", color: .amber,
            summary: "Basics, deliberate practice, then a real project to prove it.",
            sections: [
                s("Basics", [t("Pick one beginner course or book", p: 2), t("Learn the core vocabulary"),
                             t("Study 30 min", every: "every weekday")]),
                s("Practice", [t("Do one small exercise", every: "every day"), t("Get feedback from someone better"),
                               t("Write down what you learned this week", every: "every sun")]),
                s("Projects", [t("Plan a small project", p: 2), t("Build it"), t("Share it")]),
            ]),
        ProjectTemplate(
            id: "language", name: "Learn a Language", category: .learning,
            symbol: "character.bubble.fill", color: .teal,
            summary: "Daily vocab, weekly speaking, and immersion that sticks.",
            sections: [
                s("Daily", [t("Vocabulary app 15 min", every: "every day"),
                            t("Listen to a podcast in the language", every: "every weekday")]),
                s("Weekly", [t("Conversation practice / tutor", p: 2, every: "every sat"),
                             t("Watch a show with subtitles", every: "every fri")]),
                s("Milestones", [t("Introduce yourself without notes"), t("Order food in the language"),
                                 t("Read a short article"), t("Hold a 10-minute conversation", p: 1)]),
            ]),
        ProjectTemplate(
            id: "reading", name: "Reading List", category: .learning,
            symbol: "books.vertical.fill", color: .taupe,
            summary: "Want to read → Reading → Finished, with notes for each book.",
            viewMode: .board,
            sections: [
                s("Want to read", [t("Add a book you’ve been meaning to read"), t("Ask a friend for a recommendation")]),
                s("Reading", [t("Read 20 pages", every: "every day")]),
                s("Finished", []),
            ]),

        // MARK: Life
        ProjectTemplate(
            id: "weekly-review", name: "Weekly Review", category: .life,
            symbol: "arrow.clockwise.circle.fill", color: .mint,
            summary: "A 20-minute Sunday reset: clear, review, plan.",
            looseTasks: [t("Weekly review", "Get clear, get current, get creative.", p: 2, every: "every sun", sub: ["Empty the Inbox", "Review last week’s calendar", "Look at next week’s calendar",
                            "Review each project", "Pick 3 priorities for the week"])],
            sections: []),
        ProjectTemplate(
            id: "morning", name: "Morning Routine", category: .life,
            symbol: "sunrise.fill", color: .orange,
            summary: "A calm start, every day.",
            looseTasks: [t("Glass of water", every: "every day"), t("10 min stretch or walk", every: "every day"),
                         t("Make the bed", every: "every day"), t("Plan today’s top 3", p: 2, every: "every day"),
                         t("No phone for the first 30 min", every: "every day")],
            sections: []),
        ProjectTemplate(
            id: "travel", name: "Travel Packing", category: .life,
            symbol: "suitcase.fill", color: .sky,
            summary: "Never forget the charger again.",
            sections: [
                s("Before you go", [t("Check passport / ID expiry", p: 1), t("Book transport to the airport"),
                                    t("Download offline maps"), t("Tell your bank you’re travelling")]),
                s("Pack", [t("Clothes", sub: ["Tops", "Bottoms", "Underwear & socks", "Sleepwear", "Jacket"]),
                           t("Toiletries", sub: ["Toothbrush & paste", "Deodorant", "Skincare", "Medication"]),
                           t("Tech", sub: ["Phone charger", "Power bank", "Adapter", "Headphones"]),
                           t("Documents", p: 1, sub: ["Passport", "Tickets", "Insurance"])]),
                s("Leaving the house", [t("Lock windows"), t("Take out the bins"), t("Water plants")]),
            ]),
        ProjectTemplate(
            id: "meal-prep", name: "Meal Prep", category: .life,
            symbol: "fork.knife", color: .green,
            summary: "Plan, shop and cook for the week in one go.",
            sections: [
                s("Plan", [t("Choose 3–4 recipes for the week", p: 2, every: "every sat")]),
                s("Shop", [t("Write the shopping list", every: "every sat"), t("Grocery run", every: "every sat")]),
                s("Cook", [t("Batch cook and portion", every: "every sun"), t("Label containers"),
                           t("Prep snacks for the week")]),
            ]),
    ]
}

@MainActor
enum TemplateFactory {
    /// Creates a project from a template and returns it.
    @discardableResult
    static func instantiate(_ template: ProjectTemplate, name: String, color: ProjectColor,
                            in context: ModelContext) -> Project {
        let project = Project(name: name, color: color)
        project.viewMode = template.viewMode
        context.insert(project)

        var order = 0.0
        func addTask(_ spec: TemplateTask, section: TaskSection?) {
            let rule = spec.recurrence.flatMap(RecurrenceRule.init)
            let due = rule?.firstOccurrence(onOrAfter: .now, calendar: .current)
            let task = TaskItem(title: spec.title, project: project, section: section,
                                dueDate: due, priority: spec.priority, recurrence: rule)
            task.notes = spec.notes
            task.sortIndex = order
            order += 1
            context.insert(task)
            for (i, title) in spec.subtasks.enumerated() {
                let sub = TaskItem(title: title, project: project, section: section, parent: task)
                sub.sortIndex = Double(i)
                context.insert(sub)
            }
        }

        for spec in template.looseTasks { addTask(spec, section: nil) }
        for (i, sectionSpec) in template.sections.enumerated() {
            let section = TaskSection(name: sectionSpec.name, project: project)
            section.sortIndex = Double(i)
            context.insert(section)
            for spec in sectionSpec.tasks { addTask(spec, section: section) }
        }
        try? context.save()
        return project
    }
}
