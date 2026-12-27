import Observation
import SwiftUI

/// Every adjustable size in the app. Stored as JSON; missing keys fall back to defaults,
/// so new fields never break saved settings.
struct LayoutPrefs: Codable, Equatable {
    // Sidebar
    var sidebarWidth: Double = 270
    var sidebarRowPadding: Double = 6
    var sidebarIconSize: Double = 14
    var sidebarTextSize: Double = 14

    // Task list
    var listWidth: Double = 820
    var rowSpacing: Double = 9
    var checkboxSize: Double = 18
    var titleSize: Double = 14
    var metaSize: Double = 12
    var subtaskIndent: Double = 28

    // Board
    var columnWidth: Double = 290
    var cardPadding: Double = 12
    var cardSpacing: Double = 8

    // Other UI
    var headerSize: Double = 26
    var detailWidth: Double = 780
    var detailHeight: Double = 560
    var cardRadius: Double = 12
    var panelRadius: Double = 14
    var chipRadius: Double = 99

    static let standard = LayoutPrefs()

    init() {}

    // Tolerant decoding: any missing key keeps its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LayoutPrefs()
        func v(_ key: CodingKeys, _ fallback: Double) -> Double {
            (try? c.decodeIfPresent(Double.self, forKey: key)) ?? fallback
        }
        sidebarWidth = v(.sidebarWidth, d.sidebarWidth)
        sidebarRowPadding = v(.sidebarRowPadding, d.sidebarRowPadding)
        sidebarIconSize = v(.sidebarIconSize, d.sidebarIconSize)
        sidebarTextSize = v(.sidebarTextSize, d.sidebarTextSize)
        listWidth = v(.listWidth, d.listWidth)
        rowSpacing = v(.rowSpacing, d.rowSpacing)
        checkboxSize = v(.checkboxSize, d.checkboxSize)
        titleSize = v(.titleSize, d.titleSize)
        metaSize = v(.metaSize, d.metaSize)
        subtaskIndent = v(.subtaskIndent, d.subtaskIndent)
        columnWidth = v(.columnWidth, d.columnWidth)
        cardPadding = v(.cardPadding, d.cardPadding)
        cardSpacing = v(.cardSpacing, d.cardSpacing)
        headerSize = v(.headerSize, d.headerSize)
        detailWidth = v(.detailWidth, d.detailWidth)
        detailHeight = v(.detailHeight, d.detailHeight)
        cardRadius = v(.cardRadius, d.cardRadius)
        panelRadius = v(.panelRadius, d.panelRadius)
        chipRadius = v(.chipRadius, d.chipRadius)
    }

    mutating func resetSidebar(to d: LayoutPrefs = LayoutPrefs()) {
        sidebarWidth = d.sidebarWidth
        sidebarRowPadding = d.sidebarRowPadding
        sidebarIconSize = d.sidebarIconSize
        sidebarTextSize = d.sidebarTextSize
    }

    mutating func resetList(to d: LayoutPrefs = LayoutPrefs()) {
        listWidth = d.listWidth
        rowSpacing = d.rowSpacing
        checkboxSize = d.checkboxSize
        titleSize = d.titleSize
        metaSize = d.metaSize
        subtaskIndent = d.subtaskIndent
    }

    mutating func resetBoard(to d: LayoutPrefs = LayoutPrefs()) {
        columnWidth = d.columnWidth
        cardPadding = d.cardPadding
        cardSpacing = d.cardSpacing
    }

    mutating func resetOther(to d: LayoutPrefs = LayoutPrefs()) {
        headerSize = d.headerSize
        detailWidth = d.detailWidth
        detailHeight = d.detailHeight
        cardRadius = d.cardRadius
        panelRadius = d.panelRadius
        chipRadius = d.chipRadius
    }
}

@MainActor
@Observable
final class LayoutStore {
    var prefs: LayoutPrefs {
        didSet { save() }
    }

    /// Sizes for the four looks, kept apart so custom themes keep their own.
    var lookPrefs: LayoutPrefs {
        didSet { save() }
    }

    private static let key = "layoutPrefs", lookKey = "lookLayoutPrefs"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(LayoutPrefs.self, from: data) {
            prefs = decoded
        } else {
            prefs = LayoutPrefs()
        }
        lookPrefs = UserDefaults.standard.data(forKey: Self.lookKey)
            .flatMap { try? JSONDecoder().decode(LayoutPrefs.self, from: $0) } ?? Look.layout
    }

    private func save() {
        guard !Snapshot.isRequested else { return }
        for (value, key) in [(prefs, Self.key), (lookPrefs, Self.lookKey)] {
            if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
        }
    }
}

extension EnvironmentValues {
    @Entry var layout: LayoutPrefs = .standard
}

extension Theme {
    /// Font at a layout-chosen size, scaled by the theme's text size.
    func sized(_ size: Double, _ weight: Font.Weight = .regular) -> Font {
        .system(size: CGFloat(size * textScale), weight: weight, design: font.design)
    }
}
