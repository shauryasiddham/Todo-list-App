import Foundation

/// Keys and typed accessors for everything in Settings.
enum Prefs {
    // Rows & views
    static let showDescription = "showDescription"
    static let showProject = "showProject"
    static let showSubtaskCount = "showSubtaskCount"
    static let showCommentCount = "showCommentCount"
    static let defaultViewModeKey = "defaultViewMode"
    static let startPage = "startPage"

    // Sidebar
    static let sidebarOrder = "sidebarOrder"
    static let sidebarHidden = "sidebarHidden"

    // Effects
    static let completionEffect = "completionEffect"
    static let completionSound = "completionSound"
    static let haptics = "haptics"
    static let celebrateGoal = "celebrateGoal"
    static let completionDelay = "completionDelay"

    // Opening tasks & reminders
    static let openStyle = "openStyle"
    static let reminders = "reminders"
    static let eveningHour = "reminderEveningHour"
    static let morningHour = "reminderMorningHour"

    // Karma
    static let karmaEnabled = "karmaEnabled"
    static let dailyGoal = "dailyGoal"
    static let weeklyGoal = "weeklyGoal"
    static let daysOff = "daysOff"

    // Updates
    static let autoUpdates = "autoCheckUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
    static let skippedVersion = "skippedVersion"

    private static var d: UserDefaults { .standard }

    private static func bool(_ key: String, _ fallback: Bool) -> Bool {
        d.object(forKey: key) as? Bool ?? fallback
    }

    static var defaultViewMode: ViewMode {
        ViewMode(rawValue: d.string(forKey: defaultViewModeKey) ?? "") ?? .list
    }

    static var effect: CompletionEffect {
        CompletionEffect(rawValue: d.string(forKey: completionEffect) ?? "") ?? .none
    }

    static var sound: CompletionSound {
        CompletionSound(rawValue: d.string(forKey: completionSound) ?? "") ?? .pop
    }

    static var hapticsEnabled: Bool { bool(haptics, true) }
    static var celebrateGoalEnabled: Bool { bool(celebrateGoal, false) }
    static var remindersEnabled: Bool { bool(reminders, true) }
    static var eveningHourValue: Int { d.object(forKey: eveningHour) as? Int ?? 18 }
    static var morningHourValue: Int { d.object(forKey: morningHour) as? Int ?? 9 }
    static var autoCheckUpdates: Bool { bool(autoUpdates, true) }

    static var completionDelaySeconds: Double {
        d.object(forKey: completionDelay) as? Double ?? 0.8
    }

    static var dailyGoalValue: Int {
        let v = d.integer(forKey: dailyGoal)
        return v > 0 ? v : 5
    }

    static var weeklyGoalValue: Int {
        let v = d.integer(forKey: weeklyGoal)
        return v > 0 ? v : 25
    }

    /// Weekdays (1 = Sunday … 7 = Saturday) stored as "1,7".
    static var daysOffValue: Set<Int> {
        Set((d.string(forKey: daysOff) ?? "").split(separator: ",").compactMap { Int($0) })
    }

    static func setDaysOff(_ days: Set<Int>) {
        d.set(days.sorted().map(String.init).joined(separator: ","), forKey: daysOff)
    }
}

enum CompletionEffect: String, CaseIterable, Identifiable {
    case confetti, ripple, slide, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .confetti: "Confetti burst"
        case .ripple: "Ripple"
        case .slide: "Fade & slide"
        case .none: "None"
        }
    }
}

enum CompletionSound: String, CaseIterable, Identifiable {
    case pop, ding, glass, soft, none
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    /// Built-in macOS system sound names.
    var systemName: String? {
        switch self {
        case .pop: "Pop"
        case .ding: "Ping"
        case .glass: "Glass"
        case .soft: "Tink"
        case .none: nil
        }
    }
}

/// Sidebar blocks the user can reorder or hide.
enum SidebarBlock: String, CaseIterable, Identifiable {
    case inbox, today, upcoming, completed, favorites, projects
    var id: String { rawValue }
    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .completed: "Completed"
        case .favorites: "Favorites"
        case .projects: "My Projects"
        }
    }

    static func ordered(from stored: String) -> [SidebarBlock] {
        var result = stored.split(separator: ",").compactMap { SidebarBlock(rawValue: String($0)) }
        for block in allCases where !result.contains(block) { result.append(block) }
        return result
    }

    static func hidden(from stored: String) -> Set<SidebarBlock> {
        Set(stored.split(separator: ",").compactMap { SidebarBlock(rawValue: String($0)) })
    }

    static func encode(_ blocks: [SidebarBlock]) -> String { blocks.map(\.rawValue).joined(separator: ",") }
    static func encode(_ blocks: Set<SidebarBlock>) -> String { blocks.map(\.rawValue).sorted().joined(separator: ",") }
}
