import XCTest
@testable import TidalCore

final class DesignPrefsTests: XCTestCase {
    func testRoundTrip() throws {
        for prefs in [DesignPrefs.open, .panels, .bold] {
            let data = try JSONEncoder().encode(prefs)
            XCTAssertEqual(try JSONDecoder().decode(DesignPrefs.self, from: data), prefs)
        }
    }

    func testMissingUnknownAndSillyValuesFallBack() throws {
        let json = #"{"sectionStyle":"hologram","hoverStrength":7,"sectionGap":-3,"cardStyle":"joined","headerStrip":"yes","future":1}"#
        let d = try JSONDecoder().decode(DesignPrefs.self, from: Data(json.utf8))
        XCTAssertEqual(d.sectionStyle, .panel)
        XCTAssertEqual(d.hoverStrength, 1)
        XCTAssertEqual(d.sectionGap, DesignPrefs.gapRange.lowerBound)
        XCTAssertEqual(d.cardStyle, .joined)
        XCTAssertTrue(d.headerStrip)
        XCTAssertEqual(d.cardOpacity, DesignPrefs.panels.cardOpacity)
    }

    func testResettingEveryGroupRestoresTheStart() {
        var d = DesignPrefs.bold
        d.reset(.sections)
        XCTAssertEqual(d.sectionFill, DesignPrefs.standard.sectionFill)
        XCTAssertEqual(d.sectionStyle, .none)
        XCTAssertEqual(d.cardBorder, DesignPrefs.bold.cardBorder)
        for group in DesignPrefs.Group.allCases { d.reset(group) }
        XCTAssertEqual(d, .standard)
        XCTAssertEqual(d, .open, "Open is the standard design")
        for group in DesignPrefs.Group.allCases { d.reset(group, to: .panels) }
        XCTAssertEqual(d, .panels)
    }

    func testContrast() {
        let black = RGB(hex: 0), white = RGB(hex: 0xFFFFFF)
        XCTAssertEqual(black.contrast(with: white), 21, accuracy: 0.01)
        let grey = RGB(hex: 0x999999)
        XCTAssertLessThan(grey.contrast(with: white), 4.5)
        XCTAssertGreaterThanOrEqual(grey.readable(on: [white], toward: black).contrast(with: white), 4.5)
        let fine = RGB(hex: 0x555555)
        XCTAssertEqual(fine.readable(on: [white], toward: black), fine, "Colours that already work are left alone")
    }

    func testTextStaysReadableAtEveryExtreme() {
        let strong = [0xC93A32, 0xA86A10, 0x2F6FC0, 0x000000, 0xFFFFFF, 0xFFFF00].map { RGB(hex: UInt32($0)) }
        let looks: [(Bool, UInt32, UInt32, UInt32, UInt32, UInt32)] = [
            (false, 0xFAF9F5, 0xFFFFFF, 0x1F1E1B, 0x6B6860, 0xC8694A),
            (true, 0x282523, 0x34302D, 0xF1EFE8, 0xAAA69A, 0xD97F5F),
        ]
        for (dark, page, card, ink, mute, accent) in looks {
            for mask in 0..<16 {
                func pick(_ bit: Int) -> Double { mask & (1 << bit) == 0 ? 0 : 1 }
                let (fill, strength, opacity, tint) = (pick(0), pick(1), pick(2), pick(3))
                var d = DesignPrefs()
                (d.sectionFill, d.sidebarFill, d.hoverStrength, d.selectedStrength) = (fill, fill, strength, strength)
                (d.cardOpacity, d.projectTint, d.pageTint) = (opacity, tint, tint)
                let inkColor = RGB(hex: ink)
                let s = DesignSurfaces(d, dark: dark, page: RGB(hex: page), card: RGB(hex: card), ink: inkColor,
                                       accent: RGB(hex: accent), highlights: strong, projects: strong)
                let quiet = RGB(hex: mute).readable(on: s.all, toward: inkColor)
                for background in s.all {
                    XCTAssertGreaterThanOrEqual(inkColor.contrast(with: background), 4.5)
                    XCTAssertGreaterThanOrEqual(quiet.contrast(with: background), 4.5)
                }
            }
        }
    }
}
