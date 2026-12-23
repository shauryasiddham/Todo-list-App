import XCTest
@testable import TidalCore

private func utc() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

final class TodoistSyntaxTests: XCTestCase {
    let calendar = utc()
    // Tuesday 1 December 2026, 10:00 UTC
    lazy var now = date(2026, 12, 1, 10)
    lazy var parser = QuickAddParser(calendar: calendar, now: now)

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testHeadlineExample() {
        let p = parser.parse("Call mom every sun 6pm #Personal p1")
        XCTAssertEqual(p.title, "Call mom")
        XCTAssertEqual(p.recurrence?.text, "every sun")
        XCTAssertEqual(p.dueDate, date(2026, 12, 6, 18))
        XCTAssertTrue(p.hasTime)
        XCTAssertEqual(p.projectTag, "Personal")
        XCTAssertEqual(p.priority, 1)
        XCTAssertEqual(p.tokens.map(\.kind), [.recurrence, .date, .project, .priority])
    }

    func testPriorities() {
        XCTAssertEqual(parser.parse("x").priority, 4)
        XCTAssertEqual(parser.parse("x p1").priority, 1)
        XCTAssertEqual(parser.parse("x p2").priority, 2)
        XCTAssertEqual(parser.parse("x p3").priority, 3)
        XCTAssertEqual(parser.parse("x p4").priority, 4)
        XCTAssertEqual(parser.parse("x p5").title, "x p5")
    }

    func testSection() {
        let p = parser.parse("Prep agenda #Work /Meetings")
        XCTAssertEqual(p.title, "Prep agenda")
        XCTAssertEqual(p.projectTag, "Work")
        XCTAssertEqual(p.sectionTag, "Meetings")
    }

    func testSlashAloneIsTitle() {
        XCTAssertEqual(parser.parse("either / or").title, "either / or")
    }

    func testRecurrenceStartsOnFirstOccurrence() {
        XCTAssertEqual(parser.parse("Standup every weekday 9am").dueDate, date(2026, 12, 1, 9))
        XCTAssertEqual(parser.parse("Rent every 1st").dueDate, date(2026, 12, 1))
        XCTAssertEqual(parser.parse("Invoice every 15th").dueDate, date(2026, 12, 15))
        XCTAssertEqual(parser.parse("Water plants every day").dueDate, date(2026, 12, 1))
    }

    func testRecurrenceWithExplicitStart() {
        let p = parser.parse("Review every 2 weeks starting dec 10")
        // "every 2 weeks" is accepted input; the canonical (stored) text for interval 2 is "every other week".
        XCTAssertEqual(p.recurrence?.text, "every other week")
        XCTAssertEqual(p.recurrence, RecurrenceRule(interval: 2, unit: .week))
        XCTAssertEqual(p.dueDate, date(2026, 12, 10))
        XCTAssertEqual(p.title, "Review starting")
    }

    func testEveryWithoutPatternIsTitle() {
        let p = parser.parse("every time counts")
        XCTAssertNil(p.recurrence)
        XCTAssertEqual(p.title, "every time counts")
    }

    func testShorthands() {
        XCTAssertEqual(parser.parse("x daily").recurrence?.text, "every day")
        XCTAssertEqual(parser.parse("x weekly").recurrence?.text, "every week")
        XCTAssertEqual(parser.parse("x monthly").recurrence?.text, "every month")
    }
}

final class RecurrenceRuleTests: XCTestCase {
    let calendar = utc()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func rule(_ s: String) -> RecurrenceRule { RecurrenceRule(s)! }

    func testRoundTripText() {
        for text in ["every day", "every week", "every other week", "every 3 days", "every month",
                     "every year", "every weekday", "every weekend", "every mon", "every mon and thu",
                     "every other fri", "every 15th", "every 1st"] {
            XCTAssertEqual(rule(text).text, text, text)
        }
        XCTAssertEqual(rule("every thu, mon").text, "every mon and thu")
    }

    func testInvalid() {
        XCTAssertNil(RecurrenceRule("every"))
        XCTAssertNil(RecurrenceRule("every banana"))
        XCTAssertNil(RecurrenceRule("sometimes"))
    }

    func testNextOccurrence() {
        // Mon 7 Dec 2026, 09:00
        XCTAssertEqual(rule("every mon").nextOccurrence(after: date(2026, 12, 7, 9), calendar: calendar), date(2026, 12, 14, 9))
        XCTAssertEqual(rule("every other mon").nextOccurrence(after: date(2026, 12, 7, 9), calendar: calendar), date(2026, 12, 21, 9))
        XCTAssertEqual(rule("every mon and thu").nextOccurrence(after: date(2026, 12, 7), calendar: calendar), date(2026, 12, 10))
        // Fri 4 Dec → Mon 7 Dec
        XCTAssertEqual(rule("every weekday").nextOccurrence(after: date(2026, 12, 4), calendar: calendar), date(2026, 12, 7))
        XCTAssertEqual(rule("every 2 weeks").nextOccurrence(after: date(2026, 12, 1), calendar: calendar), date(2026, 12, 15))
        XCTAssertEqual(rule("every day").nextOccurrence(after: date(2026, 12, 31, 8), calendar: calendar), date(2027, 1, 1, 8))
        XCTAssertEqual(rule("every year").nextOccurrence(after: date(2026, 3, 1), calendar: calendar), date(2027, 3, 1))
    }

    func testMonthEndClamping() {
        XCTAssertEqual(rule("every 31st").nextOccurrence(after: date(2027, 1, 31), calendar: calendar), date(2027, 2, 28))
        XCTAssertEqual(rule("every 15th").nextOccurrence(after: date(2027, 1, 15), calendar: calendar), date(2027, 2, 15))
    }
}

final class KarmaTests: XCTestCase {
    let calendar = utc()
    // Tuesday 1 December 2026
    lazy var now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 20))!

    func daysAgo(_ n: Int, hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: now))!
        return calendar.date(byAdding: .hour, value: hour, to: day)!
    }

    func testSummary() {
        let completions = [daysAgo(0), daysAgo(0), daysAgo(1), daysAgo(1), daysAgo(2), daysAgo(3), daysAgo(3)]
        let s = KarmaCalculator(calendar: calendar, now: now, dailyGoal: 2, weeklyGoal: 10).summarize(completions)
        XCTAssertEqual(s.points, 7 * 5 + 3 * 10)
        XCTAssertEqual(s.todayCount, 2)
        XCTAssertEqual(s.currentStreak, 2)
        XCTAssertEqual(s.longestStreak, 2)
        XCTAssertEqual(s.last7Days, [0, 0, 0, 2, 1, 2, 2])
        XCTAssertEqual(s.level, .beginner)
    }

    func testUnfinishedTodayDoesNotBreakStreak() {
        let completions = [daysAgo(0), daysAgo(1), daysAgo(1), daysAgo(2), daysAgo(2)]
        let s = KarmaCalculator(calendar: calendar, now: now, dailyGoal: 2).summarize(completions)
        XCTAssertEqual(s.currentStreak, 2)
    }

    func testDaysOffAreSkipped() {
        // 2 days before Tuesday is Sunday (weekday 1).
        let completions = [daysAgo(0), daysAgo(0), daysAgo(1), daysAgo(1), daysAgo(3), daysAgo(3)]
        let withOff = KarmaCalculator(calendar: calendar, now: now, dailyGoal: 2, daysOff: [1]).summarize(completions)
        XCTAssertEqual(withOff.currentStreak, 3)
        let without = KarmaCalculator(calendar: calendar, now: now, dailyGoal: 2).summarize(completions)
        XCTAssertEqual(without.currentStreak, 2)
    }

    func testEmpty() {
        let s = KarmaCalculator(calendar: calendar, now: now).summarize([])
        XCTAssertEqual(s.points, 0)
        XCTAssertEqual(s.currentStreak, 0)
        XCTAssertEqual(s.longestStreak, 0)
        XCTAssertEqual(s.last4Weeks, [0, 0, 0, 0])
    }

    func testLevels() {
        XCTAssertEqual(KarmaLevel.level(for: 0), .beginner)
        XCTAssertEqual(KarmaLevel.level(for: 600), .novice)
        XCTAssertEqual(KarmaLevel.level(for: 60_000), .enlightened)
        XCTAssertNil(KarmaLevel.enlightened.next)
    }
}
