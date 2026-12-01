import XCTest
@testable import TidalCore

final class SemanticVersionTests: XCTestCase {
    func v(_ s: String) -> SemanticVersion { SemanticVersion(s)! }

    func testParsing() {
        XCTAssertEqual(v("1.2.3").components, [1, 2, 3])
        XCTAssertEqual(v("v1.2").components, [1, 2])
        XCTAssertEqual(v("V2").components, [2])
        XCTAssertEqual(v("1.4.0-beta.2").components, [1, 4, 0])
        XCTAssertEqual(v("1.4.0+build7").components, [1, 4, 0])
        XCTAssertNil(SemanticVersion(""))
        XCTAssertNil(SemanticVersion("v"))
        XCTAssertNil(SemanticVersion("1..2"))
        XCTAssertNil(SemanticVersion("one.two"))
    }

    func testComparison() {
        XCTAssertEqual(v("1.0"), v("1.0.0"))
        XCTAssertLessThan(v("1.0"), v("1.0.1"))
        XCTAssertLessThan(v("1.9.9"), v("1.10"))
        XCTAssertLessThan(v("1.2.3"), v("2"))
        XCTAssertGreaterThan(v("v2.0.0"), v("1.99"))
        XCTAssertFalse(v("1.2") < v("1.2.0"))
    }

    func testDescription() {
        XCTAssertEqual(v("v1.2.3").description, "1.2.3")
    }
}

final class GitHubReleaseTests: XCTestCase {
    let json = """
    {
      "tag_name": "v1.1.0",
      "name": "Tidal 1.1.0",
      "body": "## What's new\\n- Faster",
      "html_url": "https://github.com/example/tidal/releases/tag/v1.1.0",
      "draft": false,
      "prerelease": false,
      "assets": [
        {"name": "Tidal.zip", "browser_download_url": "https://github.com/example/tidal/releases/download/v1.1.0/Tidal.zip", "size": 2048, "extra": 1},
        {"name": "Tidal.zip.sha256", "browser_download_url": "https://github.com/example/tidal/releases/download/v1.1.0/Tidal.zip.sha256", "size": 75}
      ],
      "unused_field": {"nested": true}
    }
    """

    func testDecode() throws {
        let release = try GitHubRelease.decode(Data(json.utf8))
        XCTAssertEqual(release.tagName, "v1.1.0")
        XCTAssertEqual(release.version, SemanticVersion("1.1.0"))
        XCTAssertEqual(release.asset(named: "Tidal.zip")?.size, 2048)
        XCTAssertNotNil(release.asset(named: "Tidal.zip.sha256"))
        XCTAssertNil(release.asset(named: "Other.zip"))
        XCTAssertTrue(release.isNewer(than: SemanticVersion("1.0")!))
        XCTAssertFalse(release.isNewer(than: SemanticVersion("1.1")!))
        XCTAssertFalse(release.isNewer(than: SemanticVersion("1.2.0")!))
    }

    func testPrereleaseIsNeverOffered() throws {
        let pre = json.replacingOccurrences(of: "\"prerelease\": false", with: "\"prerelease\": true")
        let release = try GitHubRelease.decode(Data(pre.utf8))
        XCTAssertFalse(release.isNewer(than: SemanticVersion("0.1")!))
    }

    func testChecksumParsing() {
        let hash = String(repeating: "a1", count: 32)
        XCTAssertEqual(Checksum.parseSHA256("\(hash)  Tidal.zip\n"), hash)
        XCTAssertEqual(Checksum.parseSHA256(hash.uppercased()), hash)
        XCTAssertNil(Checksum.parseSHA256("nothex  Tidal.zip"))
        XCTAssertNil(Checksum.parseSHA256(""))
    }
}
