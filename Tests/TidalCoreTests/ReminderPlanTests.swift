import XCTest
@testable import TidalCore

final class ReminderPlanTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    let locale = Locale(identifier: "en_US")
    var planner: ReminderPlanner { ReminderPlanner(calendar: calendar, locale: locale) }

    func d(_ day: Int, _ h: Int = 0, _ m: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
    }
    /// Apple's formatter uses a narrow no-break space before AM/PM.
    func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    func testDateOnly() {
        let t = ReminderTask(title: "Maths", due: d(10), project: "School")
        let plan = planner.plan([t], now: d(1))
        XCTAssertEqual(plan.map(\.fireAt), [d(9, 18), d(10, 9), d(11, 9)])
        XCTAssertEqual(plan.map(\.body), ["Due tomorrow · School", "Due today · School", "Was due yesterday · School"])
        XCTAssertEqual(plan.map(\.title), ["Maths", "Maths", "Maths"])
    }

    func testWithTime() {
        let t = ReminderTask(title: "Call", due: d(10, 18), hasTime: true)
        let plan = planner.plan([t], now: d(1))
        XCTAssertEqual(plan.map(\.fireAt), [d(10, 17), d(10, 18), d(11, 9)])
        XCTAssertEqual(plan.map { plain($0.body) }, ["Due at 6 PM", "Due now", "Was due yesterday"])
    }

    func testPriorityOneGetsAnEarlyWarning() {
        let t = ReminderTask(title: "Essay", due: d(10), priority: 1)
        let plan = planner.plan([t], now: d(1))
        XCTAssertEqual(plan.first?.fireAt, d(7, 9))
        XCTAssertEqual(plan.first?.body, "Due in 3 days")
        XCTAssertEqual(plan.count, 4)
    }

    func testOverridesReplaceTheAutomaticTimes() {
        func fire(_ c: ReminderChoice, hasTime: Bool) -> Date? {
            planner.plan([ReminderTask(title: "x", due: hasTime ? d(20, 14) : d(20), hasTime: hasTime, priority: 1, choice: c)], now: d(1)).first?.fireAt
        }
        XCTAssertEqual(fire(.atTime, hasTime: true), d(20, 14))
        XCTAssertEqual(fire(.hourBefore, hasTime: true), d(20, 13))
        XCTAssertEqual(fire(.dayBefore, hasTime: true), d(19, 14))
        XCTAssertEqual(fire(.dayBefore, hasTime: false), d(19, 18))
        XCTAssertEqual(fire(.twoDaysBefore, hasTime: false), d(18, 18))
        XCTAssertEqual(fire(.weekBefore, hasTime: false), d(13, 18))
        XCTAssertNil(fire(.off, hasTime: true))
        XCTAssertNil(fire(.off, hasTime: false))
    }

    func testPastMomentsAreSkipped() {
        let t = ReminderTask(title: "Late add", due: d(10))
        XCTAssertEqual(planner.plan([t], now: d(9, 20)).map(\.fireAt), [d(10, 9), d(11, 9)])
        XCTAssertEqual(planner.plan([t], now: d(12)), [])
    }

    func testSameMomentIsGrouped() {
        let a = ReminderTask(title: "Alpha", due: d(10)), b = ReminderTask(title: "Beta", due: d(10), priority: 2)
        let plan = planner.plan([a, b], now: d(9))
        XCTAssertEqual(plan.count, 3)
        XCTAssertEqual(plan[0].title, "2 tasks due tomorrow")
        XCTAssertEqual(plan[0].body, "Beta, Alpha")
        XCTAssertEqual(plan[0].taskIDs, [b.id, a.id])
        XCTAssertEqual(plan[1].title, "2 tasks due today")
        XCTAssertEqual(plan[2].title, "2 tasks were due yesterday")
    }

    func testMixedDaysAndLongGroups() {
        let today = ReminderTask(title: "Today", due: d(10)), early = ReminderTask(title: "Early", due: d(13), priority: 1)
        XCTAssertEqual(planner.plan([today, early], now: d(10)).first?.title, "2 tasks need a look")
        let many = (1...5).map { ReminderTask(title: "T\($0)", due: d(10)) }
        XCTAssertEqual(planner.plan(many, now: d(9)).first?.body, "T1, T2, T3 and 2 more")
    }

    func testLimitKeepsTheNearest() {
        let tasks = (0..<40).map { ReminderTask(title: "T\($0)", due: calendar.date(byAdding: .day, value: $0 * 3, to: d(5))!) }
        let plan = planner.plan(tasks, now: d(1))
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(plan.map(\.fireAt), plan.map(\.fireAt).sorted())
        XCTAssertEqual(plan.first?.fireAt, d(4, 18))
        XCTAssertEqual(Set(plan.map(\.key)).count, 60)
    }

    func testCustomHours() {
        let p = ReminderPlanner(calendar: calendar, locale: locale, eveningHour: 20, morningHour: 7)
        XCTAssertEqual(p.plan([ReminderTask(title: "x", due: d(10))], now: d(1)).map(\.fireAt), [d(9, 20), d(10, 7), d(11, 7)])
    }

    func testClockChangeKeepsWallTime() {
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        // Clocks go forward on 8 March 2026.
        let plan = planner.plan([ReminderTask(title: "x", due: d(8, month: 3))], now: d(1, month: 3))
        XCTAssertEqual(plan.map { calendar.component(.hour, from: $0.fireAt) }, [18, 9, 9])
        XCTAssertEqual(plan.map { calendar.component(.day, from: $0.fireAt) }, [7, 8, 9])
    }

    func testOptions() {
        XCTAssertFalse(ReminderChoice.options(hasTime: false).contains(.hourBefore))
        XCTAssertEqual(ReminderChoice.options(hasTime: true).count, 7)
        XCTAssertEqual(ReminderChoice(rawValue: ""), .automatic)
        XCTAssertEqual(ReminderChoice.dayBefore.label, "Remind 1 day before")
    }

    func testCardHints() {
        let f = DueFormatter(calendar: calendar, locale: locale), now = d(10, 12)
        func hint(_ due: Date, _ time: Bool = false, day: Bool) -> String? {
            f.hint(for: due, hasTime: time, showsDay: day, now: now).map { plain($0.text) + ($0.isLate ? "!" : "") }
        }
        XCTAssertEqual(hint(d(9), day: false), "1 day late!")
        XCTAssertEqual(hint(d(6), day: true), "4 days late!")
        XCTAssertNil(hint(d(10), day: false))
        XCTAssertEqual(hint(d(10, 18), true, day: false), "6 PM")
        XCTAssertEqual(hint(d(10, 9, 30), true, day: false), "9:30 AM!")
        XCTAssertEqual(hint(d(10), day: true), "Today")
        XCTAssertEqual(hint(d(11, 19), true, day: true), "Tomorrow, 7 PM")
        XCTAssertNil(hint(d(12), day: true))
    }

    func testSpokenRecurrence() {
        XCTAssertEqual(RecurrenceRule("every mon and thu")?.spoken, "every Monday and Thursday")
        XCTAssertEqual(RecurrenceRule("every other week")?.spoken, "every other week")
    }
}
