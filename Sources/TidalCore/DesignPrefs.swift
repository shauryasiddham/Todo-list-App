import Foundation

/// A plain sRGB colour, for working out what stays readable.
public struct RGB: Codable, Equatable, Hashable, Sendable {
    public var r: Double, g: Double, b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init(hex: UInt32) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }

    /// `amount` of `other`, the rest of this colour. The same as laying `other` on top at that opacity.
    public func mixed(with other: RGB, _ amount: Double) -> RGB {
        let k = min(max(amount, 0), 1)
        return RGB(r: r * (1 - k) + other.r * k, g: g * (1 - k) + other.g * k, b: b * (1 - k) + other.b * k)
    }

    public var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    public func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This colour, moved toward `ink` only as far as needed to be readable on every background.
    public func readable(on backgrounds: [RGB], toward ink: RGB, minimum: Double = 4.5) -> RGB {
        guard let first = backgrounds.first else { return self }
        let darkText = ink.luminance < first.luminance
        // The hardest background is the one closest to the text.
        let hardest = backgrounds.map(\.luminance).reduce(first.luminance) { darkText ? min($0, $1) : max($0, $1) }
        for step in 0...20 {
            let candidate = mixed(with: ink, Double(step) / 20)
            let own = candidate.luminance
            if (max(own, hardest) + 0.05) / (min(own, hardest) + 0.05) >= minimum { return candidate }
        }
        return ink
    }
}

/// How the app is divided up and how strongly things stand out. Works with every look.
/// Strengths run from 0 to 1; sizes are in points.
public struct DesignPrefs: Codable, Equatable, Sendable {
    public enum SectionStyle: String, Codable, CaseIterable, Sendable { case none, line, panel, outlined }
    public enum HoverStyle: String, Codable, CaseIterable, Sendable { case tint, edge, lift, all }
    public enum HighlightColor: String, Codable, CaseIterable, Sendable { case accent, priority, project, custom }
    public enum CardStyle: String, Codable, CaseIterable, Sendable { case separate, joined }
    public enum SidebarStyle: String, Codable, CaseIterable, Sendable { case plain, panel, floating }
    public enum SidebarHighlight: String, Codable, CaseIterable, Sendable { case text, fill, bar }

    // Sections
    public var sectionStyle: SectionStyle = .panel
    public var sectionFill = 0.3
    public var sectionBorder = 0.3
    public var sectionRadius = 16.0
    public var sectionPadding = 10.0
    public var sectionGap = 18.0
    public var headerStrip = true
    public var showCount = true

    // Highlights
    public var hoverStyle: HoverStyle = .all
    public var hoverStrength = 0.5
    public var selectedStrength = 0.5
    public var highlightColor: HighlightColor = .accent
    public var customHighlight = RGB(hex: 0xC8694A)

    // Cards
    public var cardStyle: CardStyle = .separate
    public var cardOpacity = 1.0
    public var cardBorderWidth = 1.0
    public var cardBorder = 0.4
    public var cardShadow = 0.5
    public var cardGap = 8.0
    public var priorityStrip = 3.0
    public var projectTint = 0.0
    public var alwaysShowDetails = false

    // Sidebar
    public var sidebarStyle: SidebarStyle = .panel
    public var sidebarFill = 0.35
    public var sidebarDivider = true
    public var sidebarIcons = true
    public var sidebarDots = true
    public var sidebarHeadings = true
    public var sidebarHighlight: SidebarHighlight = .fill

    // Page
    public var pageTint = 0.0
    public var seeThrough = 0.0

    public static let radiusRange = 0.0...28.0, paddingRange = 4.0...24.0, gapRange = 8.0...48.0
    public static let cardGapRange = 2.0...20.0, borderWidthRange = 0.0...3.0, stripRange = 0.0...8.0
    /// Beyond this, whatever is behind the window starts to compete with the text.
    public static let seeThroughRange = 0.0...0.45

    public init() {}

    // MARK: Starting points

    /// How Tidal looks until you choose otherwise, and what resetting returns to.
    public static let standard = open

    /// Sections as panels.
    public static let panels = DesignPrefs()

    /// Tidal 3.0: nothing but cards on a page.
    public static let open: DesignPrefs = {
        var d = DesignPrefs()
        d.sectionStyle = .none
        d.sectionGap = 24
        d.headerStrip = false
        d.showCount = false
        d.hoverStyle = .lift
        d.selectedStrength = 0
        d.cardOpacity = 0.62
        d.cardBorder = 0.275
        d.priorityStrip = 0
        d.sidebarStyle = .plain
        d.sidebarDivider = false
        d.sidebarIcons = false
        d.sidebarDots = false
        d.sidebarHeadings = false
        d.sidebarHighlight = .text
        return d
    }()

    /// Stronger fills, borders and colour.
    public static let bold: DesignPrefs = {
        var d = DesignPrefs()
        d.sectionFill = 0.65
        d.sectionBorder = 0.65
        d.hoverStrength = 0.9
        d.selectedStrength = 0.9
        d.cardBorder = 0.65
        d.cardBorderWidth = 1.5
        d.cardShadow = 0.9
        d.priorityStrip = 5
        d.projectTint = 0.35
        d.sidebarFill = 0.75
        d.pageTint = 0.3
        return d
    }()

    // MARK: Groups, for resetting one at a time

    public enum Group: CaseIterable, Sendable { case sections, highlights, cards, sidebar, page }

    /// Puts one group back to how `other` has it.
    public mutating func reset(_ group: Group, to other: DesignPrefs = .standard) {
        switch group {
        case .sections:
            sectionStyle = other.sectionStyle
            sectionFill = other.sectionFill
            sectionBorder = other.sectionBorder
            sectionRadius = other.sectionRadius
            sectionPadding = other.sectionPadding
            sectionGap = other.sectionGap
            headerStrip = other.headerStrip
            showCount = other.showCount
        case .highlights:
            hoverStyle = other.hoverStyle
            hoverStrength = other.hoverStrength
            selectedStrength = other.selectedStrength
            highlightColor = other.highlightColor
            customHighlight = other.customHighlight
        case .cards:
            cardStyle = other.cardStyle
            cardOpacity = other.cardOpacity
            cardBorderWidth = other.cardBorderWidth
            cardBorder = other.cardBorder
            cardShadow = other.cardShadow
            cardGap = other.cardGap
            priorityStrip = other.priorityStrip
            projectTint = other.projectTint
            alwaysShowDetails = other.alwaysShowDetails
        case .sidebar:
            sidebarStyle = other.sidebarStyle
            sidebarFill = other.sidebarFill
            sidebarDivider = other.sidebarDivider
            sidebarIcons = other.sidebarIcons
            sidebarDots = other.sidebarDots
            sidebarHeadings = other.sidebarHeadings
            sidebarHighlight = other.sidebarHighlight
        case .page:
            pageTint = other.pageTint
            seeThrough = other.seeThrough
        }
    }

    // MARK: Loading

    /// Missing, unknown or out-of-range values fall back safely, so a setup saved by any
    /// other version of Tidal still opens.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func pick<T: Decodable>(_ key: CodingKeys, _ current: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? current
        }
        func number(_ key: CodingKeys, _ current: Double, _ range: ClosedRange<Double> = 0...1) -> Double {
            let value = pick(key, current)
            return value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : current
        }
        sectionStyle = pick(.sectionStyle, sectionStyle)
        sectionFill = number(.sectionFill, sectionFill)
        sectionBorder = number(.sectionBorder, sectionBorder)
        sectionRadius = number(.sectionRadius, sectionRadius, Self.radiusRange)
        sectionPadding = number(.sectionPadding, sectionPadding, Self.paddingRange)
        sectionGap = number(.sectionGap, sectionGap, Self.gapRange)
        headerStrip = pick(.headerStrip, headerStrip)
        showCount = pick(.showCount, showCount)
        hoverStyle = pick(.hoverStyle, hoverStyle)
        hoverStrength = number(.hoverStrength, hoverStrength)
        selectedStrength = number(.selectedStrength, selectedStrength)
        highlightColor = pick(.highlightColor, highlightColor)
        customHighlight = pick(.customHighlight, customHighlight)
        cardStyle = pick(.cardStyle, cardStyle)
        cardOpacity = number(.cardOpacity, cardOpacity)
        cardBorderWidth = number(.cardBorderWidth, cardBorderWidth, Self.borderWidthRange)
        cardBorder = number(.cardBorder, cardBorder)
        cardShadow = number(.cardShadow, cardShadow)
        cardGap = number(.cardGap, cardGap, Self.cardGapRange)
        priorityStrip = number(.priorityStrip, priorityStrip, Self.stripRange)
        projectTint = number(.projectTint, projectTint)
        alwaysShowDetails = pick(.alwaysShowDetails, alwaysShowDetails)
        sidebarStyle = pick(.sidebarStyle, sidebarStyle)
        sidebarFill = number(.sidebarFill, sidebarFill)
        sidebarDivider = pick(.sidebarDivider, sidebarDivider)
        sidebarIcons = pick(.sidebarIcons, sidebarIcons)
        sidebarDots = pick(.sidebarDots, sidebarDots)
        sidebarHeadings = pick(.sidebarHeadings, sidebarHeadings)
        sidebarHighlight = pick(.sidebarHighlight, sidebarHighlight)
        pageTint = number(.pageTint, pageTint)
        seeThrough = number(.seeThrough, seeThrough, Self.seeThroughRange)
    }

    // MARK: How strong each strength is, as an opacity

    public var paintsSections: Bool { sectionStyle == .panel }
    public var framesSections: Bool { sectionStyle == .panel || sectionStyle == .outlined }
    public var sectionAmount: Double { paintsSections ? sectionFill * 0.16 : 0 }
    public var stripAmount: Double { framesSections && headerStrip ? 0.035 : 0 }
    public var sidebarAmount: Double { sidebarStyle == .plain ? 0 : sidebarFill * 0.16 }
    public var hoverTint: Double { hoverStyle == .tint || hoverStyle == .all ? hoverStrength * 0.22 : 0 }
    public var selectedTint: Double { selectedStrength * 0.26 }
    public var projectAmount: Double { projectTint * 0.22 }
    public var pageAmount: Double { pageTint * 0.14 }
    public var noticedOpacity: Double { min(1, cardOpacity + 0.38) }
    public var lifts: Bool { hoverStyle == .lift || hoverStyle == .all }
    public var sharpens: Bool { hoverStyle != .tint }
}

/// Every background that text can land on with a given setup.
public struct DesignSurfaces {
    public let page: RGB
    public let card: RGB
    public let all: [RGB]
    /// Turns highlights and project tints down when they would drown the text. Usually 1.
    public let tintScale: Double

    /// `highlights` are the colours a highlighted card may take; `projects` the ones it may be tinted with.
    public init(_ d: DesignPrefs, dark: Bool, page base: RGB, card: RGB, ink: RGB, accent: RGB,
                highlights: [RGB], projects: [RGB]) {
        let page = base.mixed(with: accent, d.pageAmount)
        // On dark panels, cards step up a little so they still stand out.
        let card = dark && d.sectionAmount > 0 ? card.mixed(with: ink, 0.05) : card
        self.page = page
        self.card = card
        var scale = 1.0
        var found = Self.collect(d, scale, page, card, ink, highlights, projects)
        while scale > 0, found.contains(where: { ink.contrast(with: $0) < 5 }) {
            scale = max(scale - 0.1, 0)
            found = Self.collect(d, scale, page, card, ink, highlights, projects)
        }
        tintScale = scale
        all = found
    }

    private static func collect(_ d: DesignPrefs, _ scale: Double, _ page: RGB, _ card: RGB, _ ink: RGB,
                                _ highlights: [RGB], _ projects: [RGB]) -> [RGB] {
        let section = page.mixed(with: ink, d.sectionAmount)
        var found = [page, section, section.mixed(with: ink, d.stripAmount), page.mixed(with: ink, d.sidebarAmount)]
        let tints: [RGB?] = [nil] + (d.projectAmount > 0 ? projects.map(Optional.some) : [])
        for tint in tints {
            for opacity in [d.cardOpacity, d.noticedOpacity] {
                var rest = section.mixed(with: card, opacity)
                if let tint { rest = rest.mixed(with: tint, d.projectAmount * scale) }
                found.append(rest)
                for color in highlights {
                    found.append(rest.mixed(with: color, d.hoverTint * scale))
                    found.append(rest.mixed(with: color, d.selectedTint * scale))
                }
            }
        }
        return found
    }
}
