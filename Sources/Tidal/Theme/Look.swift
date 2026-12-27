import AppKit
import SwiftUI
import TidalCore

/// The four complete designs. Each has a light and a dark version, chosen to work as a whole,
/// so there is nothing to tune.
enum Look: String, CaseIterable, Identifiable {
    case clay, ink, tide, dusk

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var summary: String {
        switch self {
        case .clay: "Warm paper and ink"
        case .ink: "Black, white, nothing else"
        case .tide: "Mist and deep water"
        case .dusk: "Plum and soft rose"
        }
    }

    func palette(dark: Bool) -> Palette {
        switch (self, dark) {
        case (.clay, false): Palette(dark: false, bg: 0xFAF9F5, card: 0xFFFFFF, ink: 0x1F1E1B, mute: 0x6B6860, accent: 0xC8694A, accentText: 0xA04A2E, onAccent: 0xFFFFFF, ring: 0x918D82, type: .serif)
        case (.clay, true): Palette(dark: true, bg: 0x282523, card: 0x34302D, ink: 0xF1EFE8, mute: 0xAAA69A, accent: 0xD97F5F, accentText: 0xE69D80, onAccent: 0x1F1E1B, ring: 0x7F7B71, type: .serif)
        case (.ink, false): Palette(dark: false, bg: 0xFFFFFF, card: 0xFFFFFF, ink: 0x0A0A0A, mute: 0x666666, accent: 0x0A0A0A, accentText: 0x0A0A0A, onAccent: 0xFFFFFF, ring: 0x8C8C8C, type: .sans)
        case (.ink, true): Palette(dark: true, bg: 0x000000, card: 0x0F0F0F, ink: 0xFFFFFF, mute: 0x9C9C9C, accent: 0xFFFFFF, accentText: 0xFFFFFF, onAccent: 0x000000, ring: 0x707070, type: .sans)
        case (.tide, false): Palette(dark: false, bg: 0xF3F6F5, card: 0xFFFFFF, ink: 0x14211F, mute: 0x56665F, accent: 0x1F6F66, accentText: 0x1A6058, onAccent: 0xFFFFFF, ring: 0x7B8B85, type: .rounded)
        case (.tide, true): Palette(dark: true, bg: 0x111918, card: 0x19231F, ink: 0xE6EFEC, mute: 0x95A8A2, accent: 0x6FBFB2, accentText: 0x86CFC3, onAccent: 0x0D1514, ring: 0x667872, type: .rounded)
        case (.dusk, false): Palette(dark: false, bg: 0xF7F4F6, card: 0xFFFFFF, ink: 0x2A2430, mute: 0x6E6475, accent: 0xA8506A, accentText: 0x96435C, onAccent: 0xFFFFFF, ring: 0x8E8495, type: .lightSerif)
        case (.dusk, true): Palette(dark: true, bg: 0x1D1A21, card: 0x28242E, ink: 0xEEE9F0, mute: 0xABA1B2, accent: 0xD98BA0, accentText: 0xE3A2B4, onAccent: 0x1D1A21, ring: 0x7D7385, type: .lightSerif)
        }
    }

    /// The same design expressed as a `Theme`, for the sheets and pickers that use one.
    func theme(dark: Bool, appearance: Theme.Appearance) -> Theme {
        let p = palette(dark: dark)
        var t = Theme(id: Self.ids[self] ?? UUID(), name: title, isBuiltIn: true)
        t.appearance = appearance
        t.backgroundKind = .solid
        t.backgroundColors = [p.bg]
        t.accent = p.accent
        t.glass = .off
        t.style = .crisp
        t.cornerRadius = 14
        t.sidebarColor = p.bg
        t.cardColor = p.card
        t.panelColor = p.card
        t.borderOpacity = 0.11
        t.shadowDepth = 0.4
        t.font = self == .tide ? .rounded : .system
        t.headingFont = switch self {
        case .clay, .dusk: .serif
        case .ink: .system
        case .tide: .rounded
        }
        t.headingWeight = self == .ink ? .bold : (self == .tide ? .medium : .regular)
        t.motionBounce = 0
        return t
    }

    private static let ids: [Look: UUID] = [
        .clay: UUID(uuidString: "6E1D0003-0000-4000-8000-000000000001")!,
        .ink: UUID(uuidString: "6E1D0003-0000-4000-8000-000000000002")!,
        .tide: UUID(uuidString: "6E1D0003-0000-4000-8000-000000000003")!,
        .dusk: UUID(uuidString: "6E1D0003-0000-4000-8000-000000000004")!,
    ]

    /// Sizes that belong to the designs. Custom themes use the sizes set in Advanced instead.
    static let layout: LayoutPrefs = {
        var l = LayoutPrefs()
        l.sidebarWidth = 208
        l.sidebarRowPadding = 5
        l.sidebarTextSize = 14
        l.listWidth = 680
        l.rowSpacing = 12
        l.checkboxSize = 20
        l.titleSize = 15
        l.metaSize = 12.5
        l.columnWidth = 262
        l.cardPadding = 13
        l.cardSpacing = 9
        l.headerSize = 36
        l.detailWidth = 600
        l.detailHeight = 640
        l.cardRadius = 14
        l.panelRadius = 18
        return l
    }()
}

/// The colours and lettering every screen draws with.
struct Palette: Equatable {
    enum Lettering: Equatable {
        case serif, lightSerif, sans, rounded
        case theme(Theme)
    }

    var dark: Bool
    var bg: CodableColor
    var card: CodableColor
    var ink: CodableColor
    var mute: CodableColor
    var accent: CodableColor
    var accentText: CodableColor
    var onAccent: CodableColor
    var ring: CodableColor
    var type: Lettering
    /// Custom themes keep their gradient or photo behind everything.
    var usesThemeBackground = false
    var surfaceOpacity: Double = 1
    /// How the app is divided up; see `designed(by:highContrast:)`.
    var design = DesignPrefs.open
    var highContrast = false
    private var tintScale = 1.0

    init(dark: Bool, bg: UInt32, card: UInt32, ink: UInt32, mute: UInt32, accent: UInt32, accentText: UInt32,
         onAccent: UInt32, ring: UInt32, type: Lettering) {
        self.dark = dark
        self.bg = CodableColor(hex: bg)
        self.card = CodableColor(hex: card)
        self.ink = CodableColor(hex: ink)
        self.mute = CodableColor(hex: mute)
        self.accent = CodableColor(hex: accent)
        self.accentText = CodableColor(hex: accentText)
        self.onAccent = CodableColor(hex: onAccent)
        self.ring = CodableColor(hex: ring)
        self.type = type
    }

    /// Derives the same roles from a custom or older built-in theme.
    init(theme: Theme) {
        let isDark = theme.resolvesDark
        self.init(dark: isDark, bg: isDark ? 0x15171B : 0xF7F7F8, card: isDark ? 0x1F2228 : 0xFFFFFF,
                  ink: isDark ? 0xF2F2F3 : 0x1B1C1E, mute: isDark ? 0xA3A6AD : 0x63666D,
                  accent: 0, accentText: 0, onAccent: 0, ring: isDark ? 0x767A82 : 0x8D9097, type: .theme(theme))
        if let first = theme.backgroundColors.first { bg = first }
        if let custom = theme.cardColor { card = custom }
        accent = theme.accent
        accentText = Self.readable(theme.accent, on: isDark)
        onAccent = theme.accent.luminance > 0.45 ? CodableColor(hex: 0x111111) : CodableColor(hex: 0xFFFFFF)
        usesThemeBackground = true
        surfaceOpacity = theme.isCrisp ? theme.surfaceOpacity : (theme.glass == .off ? 0.95 : 0.72)
    }

    /// Same design, different accent: used by projects set to Auto.
    func accented(_ color: CodableColor) -> Palette {
        var p = self
        p.accent = color
        p.accentText = Self.readable(color, on: dark)
        p.onAccent = color.luminance > 0.4 ? CodableColor(hex: 0x151515) : CodableColor(hex: 0xFFFFFF)
        return p
    }

    private static func readable(_ color: CodableColor, on dark: Bool) -> CodableColor {
        ThemeStore.mix(color, with: CodableColor(hex: dark ? 0xFFFFFF : 0x000000), dark ? 0.3 : 0.32)
    }

    // MARK: Design

    /// Applies the user's design, then nudges the quiet text toward the main colour wherever a
    /// background would make it hard to read.
    func designed(by d: DesignPrefs, highContrast: Bool = false) -> Palette {
        var q = self
        q.design = d
        q.highContrast = highContrast
        let highlights: [RGB] = switch d.highlightColor {
        case .accent: [accent.rgb]
        case .priority: [accent.rgb] + (1...3).map { CodableColor(hex: priorityHex($0) ?? 0).rgb }
        case .project: [accent.rgb] + Self.projectColors
        case .custom: [d.customHighlight]
        }
        let s = DesignSurfaces(d, dark: dark, page: bg.rgb, card: card.rgb, ink: ink.rgb, accent: accent.rgb,
                               highlights: highlights, projects: Self.projectColors)
        q.bg = CodableColor(s.page)
        q.card = CodableColor(s.card)
        q.tintScale = s.tintScale
        let wanted = highContrast ? 7.0 : 4.5
        q.mute = CodableColor(mute.rgb.readable(on: s.all, toward: ink.rgb, minimum: wanted))
        q.accentText = CodableColor(accentText.rgb.readable(on: s.all, toward: ink.rgb, minimum: wanted))
        return q
    }

    private static let projectColors = ProjectColor.allCases.map { CodableColor($0.color).rgb }

    private var edgeBoost: Double { highContrast ? 2.2 : 1 }
    private func line(_ amount: Double) -> Color { ink.color.opacity(min(amount * edgeBoost, 0.85)) }

    var sectionFill: Color { ink.color.opacity(design.sectionAmount) }
    var sectionStrip: Color { ink.color.opacity(design.stripAmount) }
    var sectionEdge: Color { line(design.sectionBorder * 0.4) }
    var sidebarFill: Color { ink.color.opacity(design.sidebarAmount) }

    /// The colour a task lights up in.
    func highlight(priority level: Int, project: Color?) -> Color {
        switch design.highlightColor {
        case .accent: tint
        case .priority: priority(level) ?? tint
        case .project: project ?? tint
        case .custom: CodableColor(design.customHighlight).color
        }
    }

    func tintAmount(hovering: Bool, selected: Bool) -> Double {
        max(hovering ? design.hoverTint : 0, selected ? design.selectedTint : 0) * tintScale
    }

    /// The filled sidebar row for the page you're on.
    var sidebarSelected: Double { (0.08 + design.selectedStrength * 0.1) * tintScale }
    var projectAmount: Double { design.projectAmount * tintScale }

    func cardFill(noticed: Bool) -> Color {
        card.color.opacity((noticed ? design.noticedOpacity : design.cardOpacity) * surfaceOpacity)
    }

    func cardEdge(noticed: Bool) -> Color {
        let extra = noticed && design.sharpens ? design.hoverStrength * 0.32 : 0
        return line(design.cardBorder * 0.4 + extra)
    }

    // MARK: Roles

    var page: Color { bg.color }
    var surface: Color { card.color.opacity(surfaceOpacity) }
    var text: Color { ink.color }
    var quiet: Color { mute.color }
    var tint: Color { accent.color }
    var tintText: Color { accentText.color }
    var onTint: Color { onAccent.color }
    var circle: Color { ring.color }
    var edge: Color { line(0.11) }
    var strongEdge: Color { line(0.27) }
    var wash: Color { ink.color.opacity(0.05) }
    var strongWash: Color { ink.color.opacity(0.09) }
    /// A small raised piece on a washed background: white in light looks, visibly lighter in dark ones.
    var raised: Color { dark ? ThemeStore.mix(card, with: ink, 0.17).color : card.color }
    var lift: Double { dark ? 0.3 : 0.075 }

    func priority(_ p: Int) -> Color? { priorityHex(p).map { CodableColor(hex: $0).color } }

    private func priorityHex(_ p: Int) -> UInt32? {
        switch p {
        case 1: dark ? 0xF0857C : 0xC93A32
        case 2: dark ? 0xE0A85A : 0xA86A10
        case 3: dark ? 0x7FB0EA : 0x2F6FC0
        default: nil
        }
    }

    // MARK: Lettering

    func heading(_ size: Double) -> Font {
        switch type {
        case .serif: .system(size: size, weight: .regular, design: .serif)
        case .lightSerif: .system(size: size, weight: .light, design: .serif)
        case .sans: .system(size: size, weight: .bold, design: .default)
        case .rounded: .system(size: size, weight: .medium, design: .rounded)
        case .theme(let t): t.heading(size)
        }
    }

    var headingTracking: Double {
        switch type {
        case .serif: -0.012
        case .lightSerif: -0.008
        case .sans: -0.03
        case .rounded: -0.018
        case .theme: 0
        }
    }

    func body(_ size: Double, _ weight: Font.Weight = .regular) -> Font {
        switch type {
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .theme(let t): t.sized(size, weight)
        default: .system(size: size, weight: weight)
        }
    }

    func nsBody(_ size: Double, _ weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let design: NSFontDescriptor.SystemDesign = switch type {
        case .rounded: .rounded
        case .theme(let t): switch t.font {
            case .system: .default
            case .rounded: .rounded
            case .serif: .serif
            case .mono: .monospaced
            }
        default: .default
        }
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }
}

extension CodableColor {
    init(_ rgb: RGB) { self.init(r: rgb.r, g: rgb.g, b: rgb.b) }
    var rgb: RGB { RGB(r: r, g: g, b: b) }
    var luminance: Double { rgb.luminance }
}

extension EnvironmentValues {
    @Entry var palette: Palette = Look.clay.palette(dark: false)
}

/// A page heading in the look's own lettering.
struct Heading: View {
    let text: String
    let size: Double
    @Environment(\.palette) private var p

    init(_ text: String, size: Double) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(p.heading(size))
            .tracking(size * p.headingTracking)
            .foregroundStyle(p.text)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// How a task opens when you click it.
enum OpenStyle: String, CaseIterable, Identifiable {
    case grow, beside, popup
    var id: String { rawValue }
    var title: String {
        switch self {
        case .grow: "Grows in place"
        case .beside: "Slides in beside"
        case .popup: "Pop-up"
        }
    }
    var summary: String {
        switch self {
        case .grow: "The task unfolds where it is."
        case .beside: "A panel joins the list."
        case .popup: "A window over the list."
        }
    }
}
