import Foundation

/// What a recognised piece of quick-add text means.
public enum TokenKind: Sendable, Equatable {
    case date
    case project
    case section
    case priority
    case recurrence
}

/// A recognised span of the input (e.g. `tomorrow 7pm`, `#Work`, `p1`, `every mon`).
public struct ParsedToken: Sendable, Equatable {
    public let kind: TokenKind
    public let range: Range<String.Index>
    public let text: String
}

/// The result of parsing a quick-add line such as `Call mom every sun 6pm #Personal p1`.
public struct ParsedTask: Sendable, Equatable {
    /// The task title with every recognised token removed.
    public var title: String
    /// When the task is due. Start of day when `hasTime` is false.
    public var dueDate: Date?
    /// Whether `dueDate` carries a meaningful time of day.
    public var hasTime: Bool
    /// The project tag as typed, without the leading `#`.
    public var projectTag: String?
    /// The section tag as typed, without the leading `/`.
    public var sectionTag: String?
    /// Todoist-style: 1 = highest (red) … 4 = none.
    public var priority: Int
    /// A repeating schedule, e.g. "every mon".
    public var recurrence: RecurrenceRule?
    /// The recognised spans, in input order.
    public var tokens: [ParsedToken]

    public static let empty = ParsedTask(
        title: "", dueDate: nil, hasTime: false, projectTag: nil, sectionTag: nil,
        priority: 4, recurrence: nil, tokens: []
    )
}

/// Parses natural-language task input, Todoist style.
///
/// Understands:
/// - Dates: `today`, `tonight`, `tomorrow`/`tmrw`, weekdays (`fri`, `friday`, `next fri`, `this fri`),
///   `weekend`, `next week`, `next month`, `in 3 days`, `in a week`, `in 2 months`,
///   `dec 5`, `5 dec`, `december 5th`, `5th of december`, optionally followed by a year.
/// - Times: `7am`, `7 pm`, `7:30pm`, `19:30`, `noon`.
/// - Recurrence: `every day`, `every weekday`, `every mon`, `every mon and thu`, `every other week`,
///   `every 2 weeks`, `every month`, `every 15th`, `every year`, `daily`, `weekly`, `monthly`.
/// - Connectors before a date/time are swallowed: `on fri`, `by friday`, `at 7pm`, `due tomorrow`.
/// - Projects `#work`, sections `/meetings`.
/// - Priority: `p1`…`p4` (also `!1`…`!3`, `!!!`, `!!`).
public struct QuickAddParser: Sendable {
    public var calendar: Calendar
    public var now: Date

    public init(calendar: Calendar = .current, now: Date = Date()) {
        self.calendar = calendar
        self.now = now
    }

    public func parse(_ input: String) -> ParsedTask {
        let words = Word.split(input)
        guard !words.isEmpty else { return .empty }

        var day: Date?
        var time: Clock?
        var projectTag: String?
        var sectionTag: String?
        var priority: Int?
        var recurrence: RecurrenceRule?
        var consumed = [Bool](repeating: false, count: words.count)
        var tokens: [ParsedToken] = []

        func consume(_ start: Int, _ length: Int, as kind: TokenKind) {
            for k in start..<(start + length) { consumed[k] = true }
            let range = words[start].range.lowerBound..<words[start + length - 1].range.upperBound
            tokens.append(ParsedToken(kind: kind, range: range, text: String(input[range])))
        }

        var i = 0
        while i < words.count {
            let word = words[i]

            if projectTag == nil, let tag = Self.tag(word.raw, prefix: "#") {
                projectTag = tag
                consume(i, 1, as: .project)
                i += 1
                continue
            }

            if sectionTag == nil, let tag = Self.tag(word.raw, prefix: "/") {
                sectionTag = tag
                consume(i, 1, as: .section)
                i += 1
                continue
            }

            if priority == nil, let p = Self.priority(word.raw) {
                priority = p
                consume(i, 1, as: .priority)
                i += 1
                continue
            }

            if recurrence == nil, let match = RecurrenceRule.match(words, at: i) {
                recurrence = match.rule
                consume(i, match.length, as: .recurrence)
                i += match.length
                continue
            }

            func isUseful(_ m: TemporalMatch) -> Bool {
                (m.day != nil && day == nil) || (m.time != nil && time == nil)
            }
            func apply(_ m: TemporalMatch) {
                if day == nil, let d = m.day { day = d }
                if time == nil, let t = m.time { time = t }
            }

            // "on friday", "at 7pm", "by tomorrow", "due dec 5"
            if Self.connectors.contains(word.key), i + 1 < words.count,
               let m = temporal(words, at: i + 1), isUseful(m) {
                apply(m)
                consume(i, m.length + 1, as: .date)
                i += m.length + 1
                continue
            }

            if let m = temporal(words, at: i), isUseful(m) {
                apply(m)
                consume(i, m.length, as: .date)
                i += m.length
                continue
            }

            i += 1
        }

        let title = words.indices
            .filter { !consumed[$0] }
            .map { words[$0].raw }
            .joined(separator: " ")

        // A repeating task with no explicit day starts on its first occurrence.
        if day == nil, let recurrence {
            day = recurrence.firstOccurrence(onOrAfter: today, calendar: calendar)
        }

        var dueDate: Date?
        var hasTime = false
        if let time {
            let base = day ?? today
            if var d = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: base) {
                // A bare time that has already passed today means tomorrow.
                if day == nil, d <= now, let next = calendar.date(byAdding: .day, value: 1, to: d) {
                    d = next
                }
                dueDate = d
                hasTime = true
            }
        } else if let day {
            dueDate = day
        }

        return ParsedTask(
            title: title,
            dueDate: dueDate,
            hasTime: hasTime,
            projectTag: projectTag,
            sectionTag: sectionTag,
            priority: priority ?? 4,
            recurrence: recurrence,
            tokens: tokens
        )
    }

    // MARK: - Tokens

    static let connectors: Set<String> = ["on", "by", "at", "due", "@"]

    static func tag(_ raw: String, prefix: Character) -> String? {
        guard raw.first == prefix else { return nil }
        let body = String(raw.dropFirst()).trimmingTrailing(Word.trailingPunctuation)
        guard !body.isEmpty,
              body.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        else { return nil }
        return body
    }

    /// Todoist priorities: p1 (highest) … p4 (none).
    static func priority(_ raw: String) -> Int? {
        switch raw.lowercased().trimmingTrailing(",;.") {
        case "p1", "!1", "!!!": return 1
        case "p2", "!2", "!!": return 2
        case "p3", "!3": return 3
        case "p4": return 4
        default: return nil
        }
    }

    // MARK: - Dates & times

    struct Clock: Equatable {
        var hour: Int
        var minute: Int
    }

    struct TemporalMatch {
        var length: Int
        var day: Date?
        var time: Clock?
    }

    var today: Date { calendar.startOfDay(for: now) }

    func temporal(_ words: [Word], at j: Int) -> TemporalMatch? {
        guard j < words.count else { return nil }
        if words[j].key == "tonight" {
            return TemporalMatch(length: 1, day: today, time: Clock(hour: 20, minute: 0))
        }
        if let match = matchDay(words, at: j) {
            return TemporalMatch(length: match.0, day: match.1, time: nil)
        }
        if let match = matchTime(words, at: j) {
            return TemporalMatch(length: match.0, day: nil, time: match.1)
        }
        return nil
    }

    func matchDay(_ words: [Word], at j: Int) -> (Int, Date)? {
        let key = words[j].key
        let next = j + 1 < words.count ? words[j + 1].key : nil
        let next2 = j + 2 < words.count ? words[j + 2].key : nil

        switch key {
        case "today", "tdy":
            return (1, today)
        case "tomorrow", "tmrw", "tmr", "tomorow", "tommorow", "tommorrow":
            return (1, addDays(1))
        case "weekend":
            return (1, upcomingWeekend())
        case "this":
            if next == "weekend" { return (2, upcomingWeekend()) }
            if let next, let wd = Self.weekdays[next] { return (2, weekday(wd, includeToday: true)) }
            return nil
        case "next":
            guard let next else { return nil }
            if next == "week" { return (2, weekday(2, includeToday: false)) }
            if next == "month" { return (2, firstOfNextMonth()) }
            if next == "weekend" {
                return (2, addDays(7, to: upcomingWeekend()))
            }
            if let wd = Self.weekdays[next] { return (2, weekday(wd, includeToday: false)) }
            return nil
        case "in":
            guard let next, let next2, let n = Self.number(next) else { return nil }
            switch next2 {
            case "day", "days", "d":
                return (3, addDays(n))
            case "week", "weeks", "wk", "wks", "w":
                return (3, addDays(7 * n))
            case "month", "months", "mo", "mos":
                guard let d = calendar.date(byAdding: .month, value: n, to: today) else { return nil }
                return (3, d)
            default:
                return nil
            }
        default:
            break
        }

        if let wd = Self.weekdays[key] {
            return (1, weekday(wd, includeToday: true))
        }

        // "dec 5", "december 5th", "dec 5 2027"
        if let month = Self.months[key], let next, let dayNum = Self.dayOfMonth(next) {
            let yearWord = next2.flatMap(Self.year)
            if let date = makeDate(month: month, day: dayNum, year: yearWord) {
                return (yearWord == nil ? 2 : 3, date)
            }
        }

        // "5 dec", "5th december", "5th of december"
        if let dayNum = Self.dayOfMonth(key), let next {
            var monthIndex = j + 1
            if next == "of" { monthIndex = j + 2 }
            // In "worksheet 3 dec 5" the 3 belongs to the title: a day after the month wins.
            let dayFollows = next != "of" && monthIndex + 1 < words.count && Self.dayOfMonth(words[monthIndex + 1].key) != nil
            if !dayFollows, monthIndex < words.count, let month = Self.months[words[monthIndex].key] {
                let yearWord = monthIndex + 1 < words.count ? Self.year(words[monthIndex + 1].key) : nil
                if let date = makeDate(month: month, day: dayNum, year: yearWord) {
                    let length = monthIndex - j + 1 + (yearWord == nil ? 0 : 1)
                    return (length, date)
                }
            }
        }

        return nil
    }

    func matchTime(_ words: [Word], at j: Int) -> (Int, Clock)? {
        let key = words[j].key
        if key == "noon" || key == "midday" { return (1, Clock(hour: 12, minute: 0)) }

        guard let parsed = Self.parseClock(key) else { return nil }
        if let meridiem = parsed.meridiem {
            guard let clock = Self.apply(meridiem: meridiem, hour: parsed.hour, minute: parsed.minute) else { return nil }
            return (1, clock)
        }
        // "7 pm"
        if j + 1 < words.count, let mer = Self.meridiem(words[j + 1].key) {
            guard let clock = Self.apply(meridiem: mer, hour: parsed.hour, minute: parsed.minute) else { return nil }
            return (2, clock)
        }
        // 24-hour "19:30" (a bare number like "7" is not treated as a time)
        if parsed.hadColon, (0...23).contains(parsed.hour) {
            return (1, Clock(hour: parsed.hour, minute: parsed.minute))
        }
        return nil
    }

    // MARK: Date helpers

    func addDays(_ n: Int, to base: Date? = nil) -> Date {
        calendar.date(byAdding: .day, value: n, to: base ?? today) ?? today
    }

    /// The next occurrence of a weekday (1 = Sunday … 7 = Saturday).
    func weekday(_ wd: Int, includeToday: Bool) -> Date {
        let current = calendar.component(.weekday, from: today)
        var delta = (wd - current + 7) % 7
        if delta == 0 && !includeToday { delta = 7 }
        return addDays(delta)
    }

    func upcomingWeekend() -> Date {
        let current = calendar.component(.weekday, from: today)
        if current == 7 || current == 1 { return today }
        return weekday(7, includeToday: false)
    }

    func firstOfNextMonth() -> Date {
        let comps = calendar.dateComponents([.year, .month], from: today)
        guard let first = calendar.date(from: comps),
              let next = calendar.date(byAdding: .month, value: 1, to: first) else { return today }
        return next
    }

    func makeDate(month: Int, day: Int, year: Int?) -> Date? {
        let thisYear = calendar.component(.year, from: today)
        func build(_ y: Int) -> Date? {
            guard let d = calendar.date(from: DateComponents(year: y, month: month, day: day)),
                  calendar.component(.day, from: d) == day,
                  calendar.component(.month, from: d) == month else { return nil }
            return d
        }
        if let year { return build(year) }
        guard let candidate = build(thisYear) else { return nil }
        // A date earlier this year means next year's.
        if candidate < today { return build(thisYear + 1) }
        return candidate
    }

    // MARK: Lexicon

    static let weekdays: [String: Int] = [
        "sunday": 1, "sun": 1,
        "monday": 2, "mon": 2,
        "tuesday": 3, "tue": 3, "tues": 3,
        "wednesday": 4, "wed": 4, "weds": 4,
        "thursday": 5, "thu": 5, "thur": 5, "thurs": 5,
        "friday": 6, "fri": 6,
        "saturday": 7, "sat": 7,
    ]

    static let months: [String: Int] = [
        "jan": 1, "january": 1,
        "feb": 2, "february": 2,
        "mar": 3, "march": 3,
        "apr": 4, "april": 4,
        "may": 5,
        "jun": 6, "june": 6,
        "jul": 7, "july": 7,
        "aug": 8, "august": 8,
        "sep": 9, "sept": 9, "september": 9,
        "oct": 10, "october": 10,
        "nov": 11, "november": 11,
        "dec": 12, "december": 12,
    ]

    static let numberWords: [String: Int] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
    ]

    static func number(_ s: String) -> Int? {
        if let n = numberWords[s] { return n }
        guard !s.isEmpty, s.count <= 3, s.allSatisfy(\.isASCIIDigit), let n = Int(s), n > 0 else { return nil }
        return n
    }

    static func dayOfMonth(_ s: String) -> Int? {
        var body = s
        for suffix in ["st", "nd", "rd", "th"] where body.hasSuffix(suffix) {
            body.removeLast(suffix.count)
            break
        }
        guard !body.isEmpty, body.count <= 2, body.allSatisfy(\.isASCIIDigit),
              let n = Int(body), (1...31).contains(n) else { return nil }
        return n
    }

    static func year(_ s: String) -> Int? {
        guard s.count == 4, s.allSatisfy(\.isASCIIDigit), let y = Int(s), (2000...2200).contains(y) else { return nil }
        return y
    }

    enum Meridiem { case am, pm }

    static func meridiem(_ s: String) -> Meridiem? {
        switch s {
        case "am", "a.m", "a.m.": return .am
        case "pm", "p.m", "p.m.": return .pm
        default: return nil
        }
    }

    static func parseClock(_ key: String) -> (hour: Int, minute: Int, meridiem: Meridiem?, hadColon: Bool)? {
        var body = key
        var meridiem: Meridiem?
        let suffixes: [(String, Meridiem)] = [("am", .am), ("pm", .pm), ("a", .am), ("p", .pm)]
        for (suffix, value) in suffixes
        where body.hasSuffix(suffix) && body.count > suffix.count {
            body.removeLast(suffix.count)
            meridiem = value
            break
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count) else { return nil }
        let hourPart = parts[0]
        guard (1...2).contains(hourPart.count), hourPart.allSatisfy(\.isASCIIDigit), let hour = Int(hourPart) else { return nil }
        var minute = 0
        if parts.count == 2 {
            let minutePart = parts[1]
            guard minutePart.count == 2, minutePart.allSatisfy(\.isASCIIDigit),
                  let m = Int(minutePart), (0...59).contains(m) else { return nil }
            minute = m
        }
        return (hour, minute, meridiem, parts.count == 2)
    }

    static func apply(meridiem: Meridiem, hour: Int, minute: Int) -> Clock? {
        guard (1...12).contains(hour) else { return nil }
        switch meridiem {
        case .am: return Clock(hour: hour == 12 ? 0 : hour, minute: minute)
        case .pm: return Clock(hour: hour == 12 ? 12 : hour + 12, minute: minute)
        }
    }
}

// MARK: - Words

struct Word {
    static let trailingPunctuation = ",;."

    let raw: String
    /// Lower-cased, with trailing `,;.` removed. Used for matching.
    let key: String
    let range: Range<String.Index>

    static func split(_ s: String) -> [Word] {
        var words: [Word] = []
        var idx = s.startIndex
        while idx < s.endIndex {
            while idx < s.endIndex, s[idx].isWhitespace { idx = s.index(after: idx) }
            guard idx < s.endIndex else { break }
            let start = idx
            while idx < s.endIndex, !s[idx].isWhitespace { idx = s.index(after: idx) }
            let raw = String(s[start..<idx])
            let key = raw.lowercased().trimmingTrailing(trailingPunctuation)
            words.append(Word(raw: raw, key: key.isEmpty ? raw.lowercased() : key, range: start..<idx))
        }
        return words
    }
}

extension String {
    func trimmingTrailing(_ chars: String) -> String {
        var s = self
        while let last = s.last, chars.contains(last) { s.removeLast() }
        return s
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
