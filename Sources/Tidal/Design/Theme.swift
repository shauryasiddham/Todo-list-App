import SwiftUI

extension Animation {
    /// The one spring used everywhere, so every motion in the app feels related.
    static let tidal = Animation.spring(duration: 0.35, bounce: 0.15)
    /// Slightly bouncier, for small playful things like the check circle.
    static let tidalPop = Animation.spring(duration: 0.3, bounce: 0.35)
}

/// Accent colour choice, picked in Settings.
enum AccentChoice: String, CaseIterable, Identifiable {
    case system, ocean, iris, mint, coral, amber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .ocean: "Ocean"
        case .iris: "Iris"
        case .mint: "Mint"
        case .coral: "Coral"
        case .amber: "Amber"
        }
    }

    /// `nil` means "follow the system accent colour".
    var color: Color? {
        switch self {
        case .system: nil
        case .ocean: Color(hex: 0x3B82F6)
        case .iris: Color(hex: 0x8B5CF6)
        case .mint: Color(hex: 0x10B981)
        case .coral: Color(hex: 0xF4675B)
        case .amber: Color(hex: 0xF59E0B)
        }
    }

    /// For swatches in Settings.
    var swatch: Color { color ?? .accentColor }
}

/// Colours a group can wear.
enum GroupColor: String, CaseIterable, Identifiable {
    case blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, brown, gray

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: Color(hex: 0x3B82F6)
        case .indigo: Color(hex: 0x6366F1)
        case .purple: Color(hex: 0xA855F7)
        case .pink: Color(hex: 0xEC4899)
        case .red: Color(hex: 0xEF4444)
        case .orange: Color(hex: 0xF97316)
        case .yellow: Color(hex: 0xEAB308)
        case .green: Color(hex: 0x22C55E)
        case .mint: Color(hex: 0x10B981)
        case .teal: Color(hex: 0x14B8A6)
        case .brown: Color(hex: 0xA16207)
        case .gray: Color(hex: 0x8E8E93)
        }
    }

    /// Next colour for an auto-created group, cycling through the palette.
    static func next(after count: Int) -> GroupColor {
        let order: [GroupColor] = [.blue, .orange, .green, .purple, .pink, .teal, .yellow, .indigo, .red, .mint, .brown, .gray]
        return order[count % order.count]
    }
}

enum GroupSymbols {
    static let all: [String] = [
        "circle.fill", "briefcase.fill", "house.fill", "heart.fill", "dumbbell.fill", "leaf.fill",
        "book.fill", "graduationcap.fill", "cart.fill", "airplane", "car.fill", "gift.fill",
        "star.fill", "flame.fill", "bolt.fill", "moon.fill", "music.note", "paintbrush.fill",
        "hammer.fill", "laptopcomputer", "dollarsign.circle.fill", "fork.knife", "pawprint.fill", "person.2.fill",
    ]
}

enum Priority {
    static func color(_ p: Int) -> Color {
        switch p {
        case 1: .red
        case 2: .orange
        case 3: .yellow
        default: .secondary
        }
    }

    static func title(_ p: Int) -> String {
        switch p {
        case 1: "High"
        case 2: "Medium"
        case 3: "Low"
        default: "None"
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum Prefs {
    static let accent = "accent"
    static let completionDelay = "completionDelay"
    static let haptics = "haptics"
    static let showGroupOnRows = "showGroupOnRows"
    static let autoUpdates = "autoCheckUpdates"
    static let lastUpdateCheck = "lastUpdateCheck"
    static let skippedVersion = "skippedVersion"

    static var autoCheckUpdates: Bool {
        UserDefaults.standard.object(forKey: autoUpdates) as? Bool ?? true
    }

    static var completionDelaySeconds: Double {
        let v = UserDefaults.standard.object(forKey: completionDelay) as? Double
        return v ?? 0.9
    }

    static var hapticsEnabled: Bool {
        UserDefaults.standard.object(forKey: haptics) as? Bool ?? true
    }
}
