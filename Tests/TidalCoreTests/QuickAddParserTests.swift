import XCTest
@testable import TidalCore

final class QuickAddParserTests: XCTestCase {
    // Tuesday 1 December 2026, 10:00 UTC
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    lazy var now = date(2026, 12, 1, 10, 0)
    lazy var parser = QuickAddParser(calendar: calendar, now: now)

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: Plain text

    func testPlainTitle() {
        let p = parser.parse("Buy coffee beans")
        XCTAssertEqual(p.title, "Buy coffee beans")
        XCTAssertNil(p.dueDate)
        XCTAssertNil(p.projectTag)
        XCTAssertEqual(p.priority, 4)
        XCTAssertTrue(p.tokens.isEmpty)
    }

    func testEmpty() {
        XCTAssertEqual(parser.parse("   "), .empty)
    }

    func testCollapsesWhitespace() {
        XCTAssertEqual(parser.parse("  call   mom  ").title, "call mom")
    }

    // MARK: The headline example

    func testFullExample() {
        let p = parser.parse("Gym tomorrow 7am #health !2")
        XCTAssertEqual(p.title, "Gym")
        XCTAssertEqual(p.dueDate, date(2026, 12, 2, 7, 0))
        XCTAssertTrue(p.hasTime)
        XCTAssertEqual(p.projectTag, "health")
        XCTAssertEqual(p.priority, 2)
        XCTAssertEqual(p.tokens.map(\.kind), [.date, .date, .project, .priority])
        XCTAssertEqual(p.tokens.map(\.text), ["tomorrow", "7am", "#health", "!2"])
    }

    func testMixedOrder() {
        let p = parser.parse("!1 #Work at 3:30pm finish the deck on friday")
        XCTAssertEqual(p.title, "finish the deck")
        XCTAssertEqual(p.dueDate, date(2026, 12, 4, 15, 30))
        XCTAssertEqual(p.projectTag, "Work")
        XCTAssertEqual(p.priority, 1)
    }

    // MARK: Days

    func testToday() {
        let p = parser.parse("Pay rent today")
        XCTAssertEqual(p.title, "Pay rent")
        XCTAssertEqual(p.dueDate, date(2026, 12, 1))
        XCTAssertFalse(p.hasTime)
    }

    func testTomorrowAbbreviation() {
        XCTAssertEqual(parser.parse("x tmrw").dueDate, date(2026, 12, 2))
    }

    func testTonight() {
        let p = parser.parse("Call mom tonight")
        XCTAssertEqual(p.title, "Call mom")
        XCTAssertEqual(p.dueDate, date(2026, 12, 1, 20, 0))
        XCTAssertTrue(p.hasTime)
    }

    func testWeekdayLaterThisWeek() {
        XCTAssertEqual(parser.parse("x friday").dueDate, date(2026, 12, 4))
        XCTAssertEqual(parser.parse("x fri").dueDate, date(2026, 12, 4))
    }

    func testWeekdayTodayMeansToday() {
        XCTAssertEqual(parser.parse("x tuesday").dueDate, date(2026, 12, 1))
    }

    func testWeekdayEarlierWrapsToNextWeek() {
        XCTAssertEqual(parser.parse("x monday").dueDate, date(2026, 12, 7))
    }

    func testNextWeekday() {
        XCTAssertEqual(parser.parse("x next tue").dueDate, date(2026, 12, 8))
        XCTAssertEqual(parser.parse("x next friday").dueDate, date(2026, 12, 4))
    }

    func testNextWeekAndMonth() {
        XCTAssertEqual(parser.parse("x next week").dueDate, date(2026, 12, 7))
        XCTAssertEqual(parser.parse("x next month").dueDate, date(2027, 1, 1))
    }

    func testWeekend() {
        XCTAssertEqual(parser.parse("hike this weekend").dueDate, date(2026, 12, 5))
        XCTAssertEqual(parser.parse("hike this weekend").title, "hike")
    }

    func testInNUnits() {
        XCTAssertEqual(parser.parse("x in 3 days").dueDate, date(2026, 12, 4))
        XCTAssertEqual(parser.parse("x in a week").dueDate, date(2026, 12, 8))
        XCTAssertEqual(parser.parse("x in 2 months").dueDate, date(2027, 2, 1))
    }

    func testInWithoutUnitIsTitle() {
        let p = parser.parse("put it in a box")
        XCTAssertEqual(p.title, "put it in a box")
        XCTAssertNil(p.dueDate)
    }

    func testMonthDay() {
        XCTAssertEqual(parser.parse("x dec 5").dueDate, date(2026, 12, 5))
        XCTAssertEqual(parser.parse("x December 25th").dueDate, date(2026, 12, 25))
        XCTAssertEqual(parser.parse("x 5th of january").dueDate, date(2027, 1, 5))
        XCTAssertEqual(parser.parse("x 14 feb").dueDate, date(2027, 2, 14))
    }

    func testNumberBeforeAMonthDayStaysInTitle() {
        let p = parser.parse("Maths worksheet 3 dec 5")
        XCTAssertEqual(p.title, "Maths worksheet 3")
        XCTAssertEqual(p.dueDate, date(2026, 12, 5))
        XCTAssertEqual(parser.parse("x 3 dec 5pm").dueDate, date(2026, 12, 3, 17, 0))
        XCTAssertEqual(parser.parse("x 3 dec 2028").dueDate, date(2028, 12, 3))
    }

    func testPastMonthDayRollsToNextYear() {
        XCTAssertEqual(parser.parse("x nov 3").dueDate, date(2027, 11, 3))
    }

    func testExplicitYear() {
        XCTAssertEqual(parser.parse("x mar 3 2028").dueDate, date(2028, 3, 3))
    }

    func testInvalidDateIsTitle() {
        let p = parser.parse("x feb 30")
        XCTAssertNil(p.dueDate)
        XCTAssertEqual(p.title, "x feb 30")
    }

    func testMonthWithoutDayIsTitle() {
        XCTAssertEqual(parser.parse("plan may trip").title, "plan may trip")
    }

    // MARK: Times

    func testTimeFormats() {
        XCTAssertEqual(parser.parse("x tomorrow 7pm").dueDate, date(2026, 12, 2, 19, 0))
        XCTAssertEqual(parser.parse("x tomorrow 7 pm").dueDate, date(2026, 12, 2, 19, 0))
        XCTAssertEqual(parser.parse("x tomorrow 7:45am").dueDate, date(2026, 12, 2, 7, 45))
        XCTAssertEqual(parser.parse("x tomorrow 19:30").dueDate, date(2026, 12, 2, 19, 30))
        XCTAssertEqual(parser.parse("x tomorrow at noon").dueDate, date(2026, 12, 2, 12, 0))
        XCTAssertEqual(parser.parse("x tomorrow 12am").dueDate, date(2026, 12, 2, 0, 0))
    }

    func testTimeBeforeDay() {
        let p = parser.parse("standup 9:15am tomorrow")
        XCTAssertEqual(p.title, "standup")
        XCTAssertEqual(p.dueDate, date(2026, 12, 2, 9, 15))
    }

    func testBareTimeLaterToday() {
        XCTAssertEqual(parser.parse("x at 5pm").dueDate, date(2026, 12, 1, 17, 0))
    }

    func testBareTimeAlreadyPassedMeansTomorrow() {
        XCTAssertEqual(parser.parse("x 8am").dueDate, date(2026, 12, 2, 8, 0))
    }

    func testBareNumberIsNotTime() {
        let p = parser.parse("read 7 chapters")
        XCTAssertNil(p.dueDate)
        XCTAssertEqual(p.title, "read 7 chapters")
    }

    func testInvalidTimesAreTitle() {
        XCTAssertNil(parser.parse("x 13pm").dueDate)
        XCTAssertNil(parser.parse("x 25:00").dueDate)
        XCTAssertNil(parser.parse("x 7:6pm").dueDate)
    }

    func testDanglingConnectorStaysInTitle() {
        XCTAssertEqual(parser.parse("meet at the cafe").title, "meet at the cafe")
    }

    func testOnlyFirstDateIsUsed() {
        let p = parser.parse("move meeting from friday to monday")
        XCTAssertEqual(p.dueDate, date(2026, 12, 4))
        XCTAssertEqual(p.title, "move meeting from to monday")
    }

    // MARK: Groups & priority

    func testProjectWithPunctuation() {
        let p = parser.parse("ship it #side-project,")
        XCTAssertEqual(p.projectTag, "side-project")
        XCTAssertEqual(p.title, "ship it")
    }

    func testHashAloneIsTitle() {
        XCTAssertNil(parser.parse("item # 4").projectTag)
        XCTAssertEqual(parser.parse("item # 4").title, "item # 4")
    }

    func testOnlyFirstProjectIsUsed() {
        let p = parser.parse("x #a #b")
        XCTAssertEqual(p.projectTag, "a")
        XCTAssertEqual(p.title, "x #b")
    }

    func testPriorities() {
        XCTAssertEqual(parser.parse("x !1").priority, 1)
        XCTAssertEqual(parser.parse("x !3").priority, 3)
        XCTAssertEqual(parser.parse("x !!!").priority, 1)
        XCTAssertEqual(parser.parse("x !!").priority, 2)
        XCTAssertEqual(parser.parse("x !4").priority, 4)
        XCTAssertEqual(parser.parse("x !4").title, "x !4")
        XCTAssertEqual(parser.parse("wow!").title, "wow!")
    }

    func testTokenRangesPointIntoInput() {
        let input = "Gym tomorrow 7am #health !2"
        let p = parser.parse(input)
        for token in p.tokens {
            XCTAssertEqual(String(input[token.range]), token.text)
        }
    }
}

final class DueFormatterTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testRelativeLabels() {
        let f = DueFormatter(calendar: calendar, locale: Locale(identifier: "en_US"))
        let now = date(2026, 12, 1, 10)
        XCTAssertEqual(f.dayLabel(for: date(2026, 12, 1), now: now), "Today")
        XCTAssertEqual(f.dayLabel(for: date(2026, 12, 2), now: now), "Tomorrow")
        XCTAssertEqual(f.dayLabel(for: date(2026, 11, 30), now: now), "Yesterday")
        XCTAssertEqual(f.dayLabel(for: date(2026, 12, 4), now: now), "Friday")
    }

    func testUrgency() {
        let f = DueFormatter(calendar: calendar)
        let now = date(2026, 12, 1, 10)
        XCTAssertEqual(f.urgency(of: date(2026, 11, 30), hasTime: false, now: now), .overdue)
        XCTAssertEqual(f.urgency(of: date(2026, 12, 1, 9), hasTime: true, now: now), .overdue)
        XCTAssertEqual(f.urgency(of: date(2026, 12, 1), hasTime: false, now: now), .today)
        XCTAssertEqual(f.urgency(of: date(2026, 12, 3), hasTime: false, now: now), .soon)
        XCTAssertEqual(f.urgency(of: date(2027, 1, 3), hasTime: false, now: now), .later)
    }
}
