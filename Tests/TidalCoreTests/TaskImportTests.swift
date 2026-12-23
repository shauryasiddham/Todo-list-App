import XCTest
@testable import TidalCore

final class ImportBatchTests: XCTestCase {
    func data(_ s: String) -> Data { Data(s.utf8) }

    func testDecodesValidFile() throws {
        let batch = try ImportBatch.decode(data("""
        {"version": 1, "tasks": [
          {"id": "a", "text": "Maths worksheet 3 fri #School p2", "notes": "From Mr Tan"},
          {"id": "b", "text": "Bring PE attire"}
        ]}
        """))
        XCTAssertEqual(batch.tasks.count, 2)
        XCTAssertEqual(batch.tasks[0], ImportRequest(id: "a", text: "Maths worksheet 3 fri #School p2", notes: "From Mr Tan"))
        XCTAssertNil(batch.tasks[1].notes)
    }

    func testEmptyTaskListIsValid() throws {
        XCTAssertEqual(try ImportBatch.decode(data(#"{"version": 1, "tasks": []}"#)).tasks, [])
    }

    func testRejectsGarbage() {
        XCTAssertThrowsError(try ImportBatch.decode(data("not json"))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .notJSON)
        }
        XCTAssertThrowsError(try ImportBatch.decode(data(#"{"tasks": []}"#))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .notJSON)
        }
    }

    func testRejectsOtherVersions() {
        XCTAssertThrowsError(try ImportBatch.decode(data(#"{"version": 2, "tasks": []}"#))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .unsupportedVersion(2))
        }
    }

    func testRejectsBlankFields() {
        XCTAssertThrowsError(try ImportBatch.decode(data(#"{"version": 1, "tasks": [{"id": " ", "text": "x"}]}"#))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .invalidTask(index: 0, reason: "\"id\" is empty."))
        }
        XCTAssertThrowsError(try ImportBatch.decode(data(#"{"version": 1, "tasks": [{"id": "a", "text": "ok"}, {"id": "b", "text": ""}]}"#))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .invalidTask(index: 1, reason: "\"text\" is empty."))
        }
    }

    func testRejectsOversizedInput() throws {
        let long = String(repeating: "x", count: ImportBatch.maxTextLength + 1)
        let tooLong = ImportBatch(tasks: [ImportRequest(id: "a", text: long)])
        XCTAssertThrowsError(try ImportBatch.decode(JSONEncoder().encode(tooLong)))

        let many = ImportBatch(tasks: (0...ImportBatch.maxTasks).map { ImportRequest(id: "\($0)", text: "t") })
        XCTAssertThrowsError(try ImportBatch.decode(JSONEncoder().encode(many))) {
            XCTAssertEqual($0 as? ImportBatch.Problem, .tooManyTasks(ImportBatch.maxTasks + 1))
        }
    }

    func testRoundTrip() throws {
        let batch = ImportBatch(tasks: [ImportRequest(id: "x", text: "Read chapter 4 tomorrow", notes: "n")])
        XCTAssertEqual(try ImportBatch.decode(JSONEncoder().encode(batch)), batch)
    }
}

final class ImportLedgerTests: XCTestCase {
    let r = { (id: String) in ImportRequest(id: id, text: "task \(id)") }

    func testUnseenSkipsRecordedAndRepeats() {
        var ledger = ImportLedger()
        ledger.record("a")
        let fresh = ledger.unseen([r("a"), r("b"), r("b"), r("c")])
        XCTAssertEqual(fresh.map(\.id), ["b", "c"])
    }

    func testIdsAreTrimmed() {
        var ledger = ImportLedger()
        ledger.record("  a ")
        XCTAssertTrue(ledger.contains("a"))
        XCTAssertEqual(ledger.unseen([r("a\n")]), [])
    }

    func testPruneForgetsOldEntries() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var ledger = ImportLedger()
        ledger.record("old", at: now.addingTimeInterval(-500 * 86_400))
        ledger.record("new", at: now.addingTimeInterval(-10 * 86_400))
        ledger.prune(now: now, keepDays: 400)
        XCTAssertFalse(ledger.contains("old"))
        XCTAssertTrue(ledger.contains("new"))
    }

    func testSaveAndLoad() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var ledger = ImportLedger()
        ledger.record("a", at: Date(timeIntervalSince1970: 1_800_000_000))
        try ledger.save(to: url)
        XCTAssertEqual(ImportLedger.load(from: url), ledger)
    }

    func testMissingOrCorruptFileIsEmpty() throws {
        let dir = FileManager.default.temporaryDirectory
        XCTAssertEqual(ImportLedger.load(from: dir.appendingPathComponent("nope-\(UUID().uuidString).json")), ImportLedger())
        let bad = dir.appendingPathComponent("bad-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: bad) }
        try Data("{{".utf8).write(to: bad)
        XCTAssertEqual(ImportLedger.load(from: bad), ImportLedger())
    }
}
