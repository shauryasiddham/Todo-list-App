import XCTest
@testable import TidalCore

final class FoldKeysTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testDayNamesUseTheLocalDay() {
        XCTAssertEqual(FoldKeys.day("upcoming", date(2027, 1, 5), calendar: calendar), "upcoming.2027-01-05")
        XCTAssertEqual(FoldKeys.day("upcoming", date(2027, 1, 5, 23), calendar: calendar), "upcoming.2027-01-05")
    }

    func testPassedDaysAreForgottenAndEverythingElseKept() {
        let kept: Set = ["today.earlier", "today.today", "upcoming.earlier", "upcoming.2026-12-31", "upcoming.2027-01-01",
                         "completed.2026-12-01", "project.ABC.none"]
        let all = kept.union(["upcoming.2026-12-30", "upcoming.2025-06-01"])
        XCTAssertEqual(FoldKeys.pruned(all, today: date(2026, 12, 31, 9), calendar: calendar), kept)
    }
}
