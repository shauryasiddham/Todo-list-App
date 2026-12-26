import AppKit
import SwiftUI

// MARK: - Colour that survives JSON

struct CodableColor: Codable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double = 1

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255,
                  g: Double((hex >> 8) & 0xFF) / 255,
                  b: Double(hex & 0xFF) / 255,
                  a: alpha)
    }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .gray
        self.init(r: Double(ns.redComponent), g: Double(ns.greenComponent),
                  b: Double(ns.blueComponent), a: Double(ns.alphaComponent))
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

// MARK: - Theme

struct Theme: Codable, Identifiable, Equatable, Hashable {
    enum Appearance: String, Codable, CaseIterable, Identifiable {
        case system, light, dark
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var colorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }
    }

    enum BackgroundKind: String, Codable, CaseIterable, Identifiable {
        case solid, gradient, image
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    enum Glass: String, Codable, CaseIterable, Identifiable {
        case off, subtle, full
        var id: String { rawValue }
        var title: String {
            switch self {
            case .off: "Off"
            case .subtle: "Frosted"
            case .full: "Liquid Glass"
            }
        }
    }

    enum FontChoice: String, Codable, CaseIterable, Identifiable {
        case system, rounded, serif, mono
        var id: String { rawValue }
        var title: String {
            switch self {
            case .system: "SF Pro"
            case .rounded: "SF Rounded"
            case .serif: "New York"
            case .mono: "SF Mono"
            }
        }
        var design: Font.Design {
            switch self {
            case .system: .default
            case .rounded: .rounded
            case .serif: .serif
            case .mono: .monospaced
            }
        }
    }

    enum Style: String, Codable, CaseIterable, Identifiable {
        case fluid, crisp
        var id: String { rawValue }
        var title: String { self == .fluid ? "Fluid" : "Crisp" }
    }

    enum HeadingWeight: String, Codable, CaseIterable, Identifiable {
        case regular, medium, semibold, bold, heavy
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var weight: Font.Weight {
            switch self {
            case .regular: .regular
            case .medium: .medium
            case .semibold: .semibold
            case .bold: .bold
            case .heavy: .heavy
            }
        }
    }

    enum Density: String, Codable, CaseIterable, Identifiable {
        case compact, cozy, roomy
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var rowPadding: CGFloat {
            switch self {
            case .compact: 5
            case .cozy: 9
            case .roomy: 13
            }
        }
    }

    var id: UUID
    var name: String
    var isBuiltIn: Bool = false

    var appearance: Appearance = .system
    var backgroundKind: BackgroundKind = .gradient
    var backgroundColors: [CodableColor] = [CodableColor(hex: 0xF5F3FF), CodableColor(hex: 0xFDF2F8)]
    var backgroundImagePath: String?
    var backgroundBlur: Double = 18
    var backgroundDim: Double = 0.15

    var accent: CodableColor = CodableColor(hex: 0x6366F1)
    var glass: Glass = .full
    var font: FontChoice = .system
    var textScale: Double = 1
    var cornerRadius: Double = 12
    var density: Density = .cozy

    // Style: fluid (glassy) or crisp (solid panels, hairlines, soft shadows)
    var style: Style = .fluid

    // Surfaces & borders (nil colour = automatic for light/dark)
    var sidebarColor: CodableColor?
    var cardColor: CodableColor?
    var panelColor: CodableColor?
    var surfaceOpacity: Double = 1
    var borderWidth: Double = 1
    var borderColor: CodableColor?
    var borderOpacity: Double = 0.1
    var shadowDepth: Double = 0.35

    // Motion
    var motionSpeed: Double = 1
    var motionBounce: Double = 0.15
    var reduceMotion: Bool = false

    // Typography (`font` is the body font)
    var headingFont: FontChoice = .system
    var headingWeight: HeadingWeight = .bold
    var letterSpacing: Double = 0
    var lineSpacing: Double = 0

    var accentColor: Color { accent.color }

    func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size * textScale, weight: weight, design: font.design)
    }

    /// Heading font at a size, using the heading typeface and weight.
    func heading(_ size: Double) -> Font {
        .system(size: CGFloat(size * textScale), weight: headingWeight.weight, design: headingFont.design)
    }

    var isCrisp: Bool { style == .crisp }

    /// Whether this theme renders dark (resolving "system" against the current app appearance).
    var resolvesDark: Bool {
        switch appearance {
        case .dark: return true
        case .light: return false
        case .system: return NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    enum SurfaceRole { case sidebar, card, panel, chip, accent }

    func surfaceFill(_ role: SurfaceRole) -> Color {
        let dark = resolvesDark
        let custom: CodableColor?
        let auto: UInt32
        switch role {
        case .sidebar:
            custom = sidebarColor
            auto = dark ? 0x16181D : 0xF6F6F8
        case .card, .chip, .accent:
            custom = cardColor
            auto = dark ? 0x1F2228 : 0xFFFFFF
        case .panel:
            custom = panelColor
            auto = dark ? 0x1A1C21 : 0xFFFFFF
        }
        return (custom ?? CodableColor(hex: auto)).color.opacity(surfaceOpacity)
    }

    var hairline: Color {
        (borderColor?.color ?? (resolvesDark ? Color.white : Color.black)).opacity(borderOpacity)
    }

    /// The app-wide spring, shaped by Motion settings.
    var spring: Animation {
        if reduceMotion { return .easeOut(duration: 0.12) }
        return .spring(duration: 0.35 / max(motionSpeed, 0.2), bounce: motionBounce)
    }

    var popSpring: Animation {
        if reduceMotion { return .easeOut(duration: 0.1) }
        return .spring(duration: 0.3 / max(motionSpeed, 0.2), bounce: min(motionBounce + 0.2, 0.6))
    }

    var titleFont: Font { scaled(26, .bold) }
    var headlineFont: Font { .system(size: 14 * textScale, weight: .semibold, design: headingFont.design) }
    var bodyFont: Font { scaled(14) }
    var metaFont: Font { scaled(12) }
    var smallFont: Font { scaled(11, .medium) }
}

// MARK: - Presets

extension Theme {
    // Fixed IDs so the selected preset survives relaunches.
    static let glassLight = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000001")!, name: "Glass Light", isBuiltIn: true,
        appearance: .light, backgroundKind: .gradient,
        backgroundColors: [CodableColor(hex: 0xEEF2FF), CodableColor(hex: 0xF8FAFC), CodableColor(hex: 0xFDF2F8)],
        accent: CodableColor(hex: 0x6366F1), glass: .full, font: .system, cornerRadius: 12, density: .cozy
    )
    static let glassDark = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000002")!, name: "Glass Dark", isBuiltIn: true,
        appearance: .dark, backgroundKind: .gradient,
        backgroundColors: [CodableColor(hex: 0x0F172A), CodableColor(hex: 0x1E1B4B)],
        accent: CodableColor(hex: 0xA78BFA), glass: .full, font: .system, cornerRadius: 12, density: .cozy
    )
    static let midnight = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000003")!, name: "Midnight", isBuiltIn: true,
        appearance: .dark, backgroundKind: .solid,
        backgroundColors: [CodableColor(hex: 0x0B0D12)],
        accent: CodableColor(hex: 0x38BDF8), glass: .subtle, font: .system, cornerRadius: 10, density: .compact
    )
    static let aurora = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000004")!, name: "Aurora", isBuiltIn: true,
        appearance: .dark, backgroundKind: .gradient,
        backgroundColors: [CodableColor(hex: 0x1E1B4B), CodableColor(hex: 0x0F766E), CodableColor(hex: 0x312E81)],
        accent: CodableColor(hex: 0x5EEAD4), glass: .full, font: .rounded, cornerRadius: 16, density: .cozy
    )
    static let paper = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000005")!, name: "Paper", isBuiltIn: true,
        appearance: .light, backgroundKind: .solid,
        backgroundColors: [CodableColor(hex: 0xF7F3EA)],
        accent: CodableColor(hex: 0xC2410C), glass: .off, font: .serif, cornerRadius: 6, density: .roomy
    )
    static let mono = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000006")!, name: "Mono", isBuiltIn: true,
        appearance: .light, backgroundKind: .solid,
        backgroundColors: [CodableColor(hex: 0xFAFAFA)],
        accent: CodableColor(hex: 0x18181B), glass: .off, font: .mono, cornerRadius: 4, density: .compact
    )
    static let sakura = Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000007")!, name: "Sakura", isBuiltIn: true,
        appearance: .light, backgroundKind: .gradient,
        backgroundColors: [CodableColor(hex: 0xFFF1F2), CodableColor(hex: 0xFCE7F3), CodableColor(hex: 0xFDF4FF)],
        accent: CodableColor(hex: 0xE11D48), glass: .full, font: .rounded, cornerRadius: 18, density: .cozy
    )

    // Crisp: opaque panels, hairline borders, soft shadows, snappy motion.
    private static func crisp(_ base: Theme, sidebar: UInt32, card: UInt32, panel: UInt32) -> Theme {
        var t = base
        t.style = .crisp
        t.glass = .full   // only small floating accents (quick add) stay glassy
        t.sidebarColor = CodableColor(hex: sidebar)
        t.cardColor = CodableColor(hex: card)
        t.panelColor = CodableColor(hex: panel)
        t.borderWidth = 1
        t.borderOpacity = base.appearance == .dark ? 0.09 : 0.1
        t.shadowDepth = 0.3
        t.motionSpeed = 1.3
        t.motionBounce = 0.05
        t.headingWeight = .semibold
        return t
    }

    static let crispLight = crisp(Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000011")!, name: "Crisp Light", isBuiltIn: true,
        appearance: .light, backgroundKind: .solid, backgroundColors: [CodableColor(hex: 0xF1F2F5)],
        accent: CodableColor(hex: 0x4F46E5), glass: .off, font: .system, cornerRadius: 8, density: .cozy
    ), sidebar: 0xF7F7F9, card: 0xFFFFFF, panel: 0xFFFFFF)

    static let crispDark = crisp(Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000012")!, name: "Crisp Dark", isBuiltIn: true,
        appearance: .dark, backgroundKind: .solid, backgroundColors: [CodableColor(hex: 0x111317)],
        accent: CodableColor(hex: 0x818CF8), glass: .off, font: .system, cornerRadius: 8, density: .cozy
    ), sidebar: 0x15171C, card: 0x1C1F26, panel: 0x181B21)

    static let graphite = crisp(Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000013")!, name: "Graphite", isBuiltIn: true,
        appearance: .dark, backgroundKind: .solid, backgroundColors: [CodableColor(hex: 0x18181B)],
        accent: CodableColor(hex: 0xF59E0B), glass: .off, font: .system, cornerRadius: 6, density: .compact
    ), sidebar: 0x1C1C1F, card: 0x232326, panel: 0x202023)

    static let slate = crisp(Theme(
        id: UUID(uuidString: "6E1D0001-0000-4000-8000-000000000014")!, name: "Slate", isBuiltIn: true,
        appearance: .light, backgroundKind: .solid, backgroundColors: [CodableColor(hex: 0xE8EDF3)],
        accent: CodableColor(hex: 0x2563EB), glass: .off, font: .system, cornerRadius: 10, density: .cozy
    ), sidebar: 0xF1F5F9, card: 0xFFFFFF, panel: 0xF8FAFC)

    static let presets: [Theme] = [glassLight, glassDark, midnight, aurora, paper, mono, sakura,
                                   crispLight, crispDark, graphite, slate]
}

// MARK: - Tolerant decoding (old saved themes lack the newer keys)

extension Theme {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Theme(id: UUID(), name: "")
        func get<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        func opt<T: Decodable>(_ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil
        }
        self.init(id: get(.id, UUID()), name: get(.name, "Theme"))
        isBuiltIn = get(.isBuiltIn, d.isBuiltIn)
        appearance = get(.appearance, d.appearance)
        backgroundKind = get(.backgroundKind, d.backgroundKind)
        backgroundColors = get(.backgroundColors, d.backgroundColors)
        backgroundImagePath = opt(.backgroundImagePath)
        backgroundBlur = get(.backgroundBlur, d.backgroundBlur)
        backgroundDim = get(.backgroundDim, d.backgroundDim)
        accent = get(.accent, d.accent)
        glass = get(.glass, d.glass)
        font = get(.font, d.font)
        textScale = get(.textScale, d.textScale)
        cornerRadius = get(.cornerRadius, d.cornerRadius)
        density = get(.density, d.density)
        style = get(.style, d.style)
        sidebarColor = opt(.sidebarColor)
        cardColor = opt(.cardColor)
        panelColor = opt(.panelColor)
        surfaceOpacity = get(.surfaceOpacity, d.surfaceOpacity)
        borderWidth = get(.borderWidth, d.borderWidth)
        borderColor = opt(.borderColor)
        borderOpacity = get(.borderOpacity, d.borderOpacity)
        shadowDepth = get(.shadowDepth, d.shadowDepth)
        motionSpeed = get(.motionSpeed, d.motionSpeed)
        motionBounce = get(.motionBounce, d.motionBounce)
        reduceMotion = get(.reduceMotion, d.reduceMotion)
        headingFont = get(.headingFont, font)
        headingWeight = get(.headingWeight, d.headingWeight)
        letterSpacing = get(.letterSpacing, d.letterSpacing)
        lineSpacing = get(.lineSpacing, d.lineSpacing)
    }
}

extension EnvironmentValues {
    @Entry var theme: Theme = .glassLight
}

// MARK: - Project colours

enum ProjectColor: String, CaseIterable, Identifiable, Codable {
    case berry, red, orange, amber, lime, green, mint, teal, sky, blue, indigo, violet, magenta, rose, taupe, slate

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var color: Color {
        let hex: UInt32 = switch self {
        case .berry: 0xB8255F
        case .red: 0xE5484D
        case .orange: 0xF97316
        case .amber: 0xF5A524
        case .lime: 0x84CC16
        case .green: 0x22C55E
        case .mint: 0x10B981
        case .teal: 0x14B8A6
        case .sky: 0x0EA5E9
        case .blue: 0x3B82F6
        case .indigo: 0x6366F1
        case .violet: 0x8B5CF6
        case .magenta: 0xD946EF
        case .rose: 0xF43F5E
        case .taupe: 0xA8A29E
        case .slate: 0x64748B
        }
        return CodableColor(hex: hex).color
    }

    static func next(after count: Int) -> ProjectColor {
        let order: [ProjectColor] = [.blue, .orange, .green, .violet, .rose, .teal, .amber, .indigo, .berry, .sky, .lime, .magenta]
        return order[count % order.count]
    }
}

// MARK: - Priority (Todoist convention: 1 = highest, 4 = none)

enum Priority {
    static func color(_ p: Int) -> Color {
        switch p {
        case 1: CodableColor(hex: 0xEF4444).color
        case 2: CodableColor(hex: 0xF59E0B).color
        case 3: CodableColor(hex: 0x3B82F6).color
        default: .secondary
        }
    }

    static func title(_ p: Int) -> String { "Priority \(min(max(p, 1), 4))" }
    static func short(_ p: Int) -> String { "P\(min(max(p, 1), 4))" }
}

// MARK: - Motion

extension Animation {
    /// The app-wide spring. Follows the active theme's Motion settings (see `Motion`).
    static var tidal: Animation { Motion.spring }
    static var tidalPop: Animation { Motion.pop }
}

/// The active theme's motion, readable from anywhere (animations are created all over the app).
enum Motion {
    nonisolated(unsafe) static var spring: Animation = .spring(duration: 0.35, bounce: 0.15)
    nonisolated(unsafe) static var pop: Animation = .spring(duration: 0.3, bounce: 0.35)

    /// The looks' own timing: quick to start, long to settle, never overshooting.
    static let settle = Animation.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.42)
    static let standard = Animation.timingCurve(0.22, 0.8, 0.3, 1, duration: 0.26)
    static let quick = Animation.easeOut(duration: 0.14)

    static func apply(_ theme: Theme, isLook: Bool, reduceMotion: Bool) {
        if reduceMotion {
            spring = .easeOut(duration: 0.1)
            pop = .easeOut(duration: 0.1)
        } else if isLook {
            spring = settle
            pop = standard
        } else {
            spring = theme.spring
            pop = theme.popSpring
        }
    }
}
