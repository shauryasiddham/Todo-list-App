import Foundation

/// A repeating schedule such as "every mon and thu", "every 2 weeks" or "every 15th".
///
/// Stored as its canonical `text` and re-parsed on load, so what the user sees is what's saved.
public struct RecurrenceRule: Sendable, Equatable, Hashable {
    public enum Unit: String, Sendable {
        case day, week, month, year
    }

    public var interval: Int
    public var unit: Unit
    /// Calendar weekdays (1 = Sunday … 7 = Saturday) for weekly rules on specific days.
    public var weekdays: [Int]
    /// Day of the month for "every 15th".
    public var monthDay: Int?

    public init(interval: Int = 1, unit: Unit, weekdays: [Int] = [], monthDay: Int? = nil) {
        self.interval = max(1, interval)
        self.unit = unit
        self.weekdays = weekdays.sorted()
        self.monthDay = monthDay
    }

    /// Parses stored text such as "every weekday" or "every other month".
    public init?(_ text: String) {
        let words = Word.split(text)
        guard let match = Self.match(words, at: 0), match.length == words.count else { return nil }
        self = match.rule
    }

    // MARK: Text

    public var text: String {
        let names = [1: "sun", 2: "mon", 3: "tue", 4: "wed", 5: "thu", 6: "fri", 7: "sat"]
        if unit == .week, !weekdays.isEmpty {
            if weekdays == [2, 3, 4, 5, 6] { return "every weekday" }
            if weekdays == [1, 7] { return "every weekend" }
            // Monday-first ordering reads naturally.
            let ordered = weekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }
            let list = ordered.compactMap { names[$0] }.joined(separator: " and ")
            return interval == 2 ? "every other \(list)" : "every \(list)"
        }
        if unit == .month, let monthDay {
            return interval == 1 ? "every \(Self.ordinal(monthDay))" : "every \(interval) months on the \(Self.ordinal(monthDay))"
        }
        switch interval {
        case 1: return "every \(unit.rawValue)"
        case 2: return "every other \(unit.rawValue)"
        default: return "every \(interval) \(unit.rawValue)s"
        }
    }

    /// The rule as you'd say it: "every Monday and Thursday".
    public var spoken: String {
        let full = ["sun": "Sunday", "mon": "Monday", "tue": "Tuesday", "wed": "Wednesday",
                    "thu": "Thursday", "fri": "Friday", "sat": "Saturday"]
        return text.split(separator: " ").map { full[String($0)] ?? String($0) }.joined(separator: " ")
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }

    // MARK: Dates

    /// The first matching day on or after `start` (start of day).
    public func firstOccurrence(onOrAfter start: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: start)
        if unit == .week, !weekdays.isEmpty {
            for offset in 0..<7 {
                let candidate = calendar.date(byAdding: .day, value: offset, to: day) ?? day
                if weekdays.contains(calendar.component(.weekday, from: candidate)) { return candidate }
            }
        }
        if unit == .month, let monthDay {
            let thisMonth = Self.date(monthDay: monthDay, inMonthOf: day, calendar: calendar)
            if thisMonth >= day { return thisMonth }
            let next = calendar.date(byAdding: .month, value: 1, to: day) ?? day
            return Self.date(monthDay: monthDay, inMonthOf: next, calendar: calendar)
        }
        return day
    }

    /// The occurrence after `date`, keeping its time of day.
    public func nextOccurrence(after date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        var next: Date

        switch unit {
        case .day:
            next = calendar.date(byAdding: .day, value: interval, to: day) ?? day
        case .week:
            if weekdays.isEmpty {
                next = calendar.date(byAdding: .day, value: 7 * interval, to: day) ?? day
            } else {
                next = day
                for offset in 1...7 {
                    let candidate = calendar.date(byAdding: .day, value: offset, to: day) ?? day
                    if weekdays.contains(calendar.component(.weekday, from: candidate)) {
                        next = candidate
                        break
                    }
                }
                // "every other mon": skip the in-between week(s) once we wrap past the last listed day.
                let wrapped = calendar.component(.weekday, from: next) <= calendar.component(.weekday, from: day)
                if interval > 1, wrapped || weekdays.count == 1 {
                    next = calendar.date(byAdding: .day, value: 7 * (interval - 1), to: next) ?? next
                }
            }
        case .month:
            let base = calendar.date(byAdding: .month, value: interval, to: day) ?? day
            next = monthDay.map { Self.date(monthDay: $0, inMonthOf: base, calendar: calendar) } ?? base
        case .year:
            next = calendar.date(byAdding: .year, value: interval, to: day) ?? day
        }

        // Carry the original time of day across.
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: next) ?? next
    }

    /// "every 31st" in a 30-day month lands on the 30th.
    static func date(monthDay: Int, inMonthOf reference: Date, calendar: Calendar) -> Date {
        var comps = calendar.dateComponents([.year, .month], from: reference)
        let first = calendar.date(from: comps) ?? reference
        let daysInMonth = calendar.range(of: .day, in: .month, for: first)?.count ?? 28
        comps.day = min(monthDay, daysInMonth)
        return calendar.date(from: comps) ?? reference
    }

    // MARK: Parsing

    /// Matches a recurrence phrase starting at `words[i]`.
    static func match(_ words: [Word], at i: Int) -> (length: Int, rule: RecurrenceRule)? {
        guard i < words.count else { return nil }
        switch words[i].key {
        case "daily": return (1, RecurrenceRule(unit: .day))
        case "weekly": return (1, RecurrenceRule(unit: .week))
        case "monthly": return (1, RecurrenceRule(unit: .month))
        case "yearly", "annually": return (1, RecurrenceRule(unit: .year))
        case "every", "ev": break
        default: return nil
        }

        var j = i + 1
        var interval = 1
        guard j < words.count else { return nil }

        if words[j].key == "other" {
            interval = 2
            j += 1
        } else if let n = QuickAddParser.number(words[j].key), j + 1 < words.count,
                  Self.unit(words[j + 1].key) != nil {
            interval = n
            j += 1
        }
        guard j < words.count else { return nil }
        let key = words[j].key

        if let unit = Self.unit(key) {
            return (j - i + 1, RecurrenceRule(interval: interval, unit: unit))
        }
        if key == "weekday" || key == "workday" || key == "weekdays" {
            return (j - i + 1, RecurrenceRule(interval: interval, unit: .week, weekdays: [2, 3, 4, 5, 6]))
        }
        if key == "weekend" || key == "weekends" {
            return (j - i + 1, RecurrenceRule(interval: interval, unit: .week, weekdays: [1, 7]))
        }
        let hasOrdinalSuffix = ["st", "nd", "rd", "th"].contains { key.hasSuffix($0) }
        if hasOrdinalSuffix, let n = QuickAddParser.dayOfMonth(key) {
            return (j - i + 1, RecurrenceRule(interval: interval, unit: .month, monthDay: n))
        }

        // One or more weekdays: "mon", "mon and thu", "mon, wed, fri"
        var days: [Int] = []
        var end = j
        var k = j
        while k < words.count {
            let w = words[k].key.trimmingTrailing(",")
            if let wd = QuickAddParser.weekdays[w] {
                days.append(wd)
                end = k
                k += 1
            } else if (w == "and" || w == "&"), !days.isEmpty, k + 1 < words.count,
                      QuickAddParser.weekdays[words[k + 1].key.trimmingTrailing(",")] != nil {
                k += 1
            } else {
                break
            }
        }
        if !days.isEmpty {
            return (end - i + 1, RecurrenceRule(interval: interval, unit: .week, weekdays: Array(Set(days))))
        }
        return nil
    }

    static func unit(_ s: String) -> Unit? {
        switch s {
        case "day", "days": .day
        case "week", "weeks", "wk", "wks": .week
        case "month", "months": .month
        case "year", "years": .year
        default: nil
        }
    }
}
