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

    var accentColor: Color { accent.color }

    func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size * textScale, weight: weight, design: font.design)
    }

    var titleFont: Font { scaled(26, .bold) }
    var headlineFont: Font { scaled(14, .semibold) }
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

    static let presets: [Theme] = [glassLight, glassDark, midnight, aurora, paper, mono, sakura]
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
    static let tidal = Animation.spring(duration: 0.35, bounce: 0.15)
    static let tidalPop = Animation.spring(duration: 0.3, bounce: 0.35)
}
