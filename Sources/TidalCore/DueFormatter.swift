import Foundation

/// Human, relative labels for due dates: "Today", "Tomorrow", "Friday", "Dec 5", "Dec 5, 2027".
public struct DueFormatter: Sendable {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .current, locale: Locale = .current) {
        self.calendar = calendar
        self.locale = locale
    }

    public enum Urgency: Sendable, Equatable {
        case overdue, today, soon, later
    }

    public func urgency(of date: Date, hasTime: Bool, now: Date = Date()) -> Urgency {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        if day < today || (hasTime && date < now) { return .overdue }
        if day == today { return .today }
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        return days <= 6 ? .soon : .later
    }

    /// Label for the day only.
    public func dayLabel(for date: Date, now: Date = Date()) -> String {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2...6: return format(date, template: "EEEE")
        default:
            let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            return format(date, template: sameYear ? "MMMd" : "yMMMd")
        }
    }

    /// Label for the day plus the time of day when `hasTime`.
    public func label(for date: Date, hasTime: Bool, now: Date = Date()) -> String {
        let day = dayLabel(for: date, now: now)
        guard hasTime else { return day }
        return "\(day) \(format(date, template: "jmm"))"
    }

    /// The time of day: "6 PM", "7:30 PM", or "18:00" where that's the local style.
    public func timeLabel(for date: Date) -> String {
        let onTheHour = calendar.component(.minute, from: date) == 0
        let twelveHour = (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "").contains("a")
        return format(date, template: onTheHour && twelveHour ? "j" : "jmm")
    }

    /// The few words worth showing on a resting task card, or nil when nothing is pressing.
    /// `showsDay` is false where a heading already gives the day.
    public func hint(for due: Date, hasTime: Bool, showsDay: Bool, now: Date = Date()) -> (text: String, isLate: Bool)? {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: due)).day ?? 0
        if days < 0 { return (days == -1 ? "1 day late" : "\(-days) days late", true) }
        let time = hasTime ? timeLabel(for: due) : nil
        let passed = hasTime && due < now
        guard showsDay else { return time.map { ($0, passed) } }
        guard days <= 1 else { return nil }
        let day = days == 0 ? "Today" : "Tomorrow"
        return ([day, time].compactMap { $0 }.joined(separator: ", "), passed)
    }

    private func format(_ date: Date, template: String) -> String {
        FormatterCache.shared.formatter(template: template, calendar: calendar, locale: locale).string(from: date)
    }
}

/// DateFormatters are expensive to create; rows ask for labels constantly while scrolling.
final class FormatterCache: @unchecked Sendable {
    static let shared = FormatterCache()
    private var cache: [String: DateFormatter] = [:]
    private let lock = NSLock()

    func formatter(template: String, calendar: Calendar, locale: Locale) -> DateFormatter {
        let key = "\(template)|\(locale.identifier)|\(calendar.identifier)|\(calendar.timeZone.identifier)"
        lock.lock()
        defer { lock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(template)
        cache[key] = f
        return f
    }
}
