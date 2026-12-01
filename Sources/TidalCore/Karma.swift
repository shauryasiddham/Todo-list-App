import Foundation

/// Karma levels, from first task to enlightenment.
public enum KarmaLevel: Int, CaseIterable, Sendable, Comparable {
    case beginner, novice, intermediate, professional, expert, master, grandmaster, enlightened

    public var name: String {
        switch self {
        case .beginner: "Beginner"
        case .novice: "Novice"
        case .intermediate: "Intermediate"
        case .professional: "Professional"
        case .expert: "Expert"
        case .master: "Master"
        case .grandmaster: "Grandmaster"
        case .enlightened: "Enlightened"
        }
    }

    /// Points needed to reach this level.
    public var threshold: Int {
        switch self {
        case .beginner: 0
        case .novice: 500
        case .intermediate: 2_500
        case .professional: 5_000
        case .expert: 7_500
        case .master: 10_000
        case .grandmaster: 20_000
        case .enlightened: 50_000
        }
    }

    public static func level(for points: Int) -> KarmaLevel {
        allCases.last { points >= $0.threshold } ?? .beginner
    }

    public var next: KarmaLevel? { KarmaLevel(rawValue: rawValue + 1) }

    public static func < (lhs: KarmaLevel, rhs: KarmaLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct KarmaSummary: Sendable, Equatable {
    public var points: Int
    public var level: KarmaLevel
    /// 0…1 progress from this level's threshold to the next.
    public var levelProgress: Double
    public var todayCount: Int
    public var weekCount: Int
    public var dailyGoal: Int
    public var weeklyGoal: Int
    /// Consecutive days (skipping days off) that met the daily goal, ending today or yesterday.
    public var currentStreak: Int
    public var longestStreak: Int
    /// Completions per day, oldest first, ending today.
    public var last7Days: [Int]
    /// Completions per week, oldest first, ending this week.
    public var last4Weeks: [Int]
}

/// Turns a list of completion timestamps into Karma, goals and streaks.
public struct KarmaCalculator: Sendable {
    public static let pointsPerTask = 5
    public static let goalBonus = 10

    public var calendar: Calendar
    public var now: Date
    public var dailyGoal: Int
    public var weeklyGoal: Int
    /// Weekdays (1 = Sunday … 7 = Saturday) that neither count towards nor break a streak.
    public var daysOff: Set<Int>

    public init(calendar: Calendar = .current, now: Date = Date(), dailyGoal: Int = 5,
                weeklyGoal: Int = 25, daysOff: Set<Int> = []) {
        self.calendar = calendar
        self.now = now
        self.dailyGoal = max(1, dailyGoal)
        self.weeklyGoal = max(1, weeklyGoal)
        self.daysOff = daysOff
    }

    public func summarize(_ completions: [Date]) -> KarmaSummary {
        let today = calendar.startOfDay(for: now)

        var perDay: [Date: Int] = [:]
        for date in completions {
            perDay[calendar.startOfDay(for: date), default: 0] += 1
        }

        let goalDays = perDay.values.filter { $0 >= dailyGoal }.count
        let points = completions.count * Self.pointsPerTask + goalDays * Self.goalBonus
        let level = KarmaLevel.level(for: points)
        let progress: Double
        if let next = level.next {
            progress = Double(points - level.threshold) / Double(next.threshold - level.threshold)
        } else {
            progress = 1
        }

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let weekCount = perDay.filter { $0.key >= weekStart && $0.key <= today }.reduce(0) { $0 + $1.value }

        let last7 = (0..<7).reversed().map { offset -> Int in
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            return perDay[day] ?? 0
        }
        let last4 = (0..<4).reversed().map { offset -> Int in
            let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: weekStart) ?? weekStart
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            return perDay.filter { $0.key >= start && $0.key < end }.reduce(0) { $0 + $1.value }
        }

        return KarmaSummary(
            points: points,
            level: level,
            levelProgress: min(max(progress, 0), 1),
            todayCount: perDay[today] ?? 0,
            weekCount: weekCount,
            dailyGoal: dailyGoal,
            weeklyGoal: weeklyGoal,
            currentStreak: currentStreak(perDay: perDay, today: today),
            longestStreak: longestStreak(perDay: perDay),
            last7Days: last7,
            last4Weeks: last4
        )
    }

    private func isDayOff(_ day: Date) -> Bool {
        daysOff.contains(calendar.component(.weekday, from: day))
    }

    private func currentStreak(perDay: [Date: Int], today: Date) -> Int {
        var streak = 0
        var day = today
        // Today only counts once its goal is met; an unfinished today doesn't break the streak.
        if (perDay[today] ?? 0) < dailyGoal {
            day = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        }
        for _ in 0..<3650 {
            if isDayOff(day) {
                // Days off are skipped, but still count if the goal was met anyway.
                if (perDay[day] ?? 0) >= dailyGoal { streak += 1 }
            } else if (perDay[day] ?? 0) >= dailyGoal {
                streak += 1
            } else {
                break
            }
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return streak
    }

    private func longestStreak(perDay: [Date: Int]) -> Int {
        guard let first = perDay.keys.min(), let last = perDay.keys.max() else { return 0 }
        var best = 0
        var run = 0
        var day = first
        while day <= last {
            let met = (perDay[day] ?? 0) >= dailyGoal
            if met {
                run += 1
                best = max(best, run)
            } else if !isDayOff(day) {
                run = 0
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return best
    }
}
