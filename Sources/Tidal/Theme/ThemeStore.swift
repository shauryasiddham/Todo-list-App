import AppKit
import Observation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Holds the built-in and custom themes and which one is active. Persists to UserDefaults as JSON.
@MainActor
@Observable
final class ThemeStore {
    private(set) var customThemes: [Theme] = []
    /// Choosing a custom theme here turns the look off.
    var selectedID: UUID {
        didSet {
            remember(selectedID.uuidString, forKey: Self.selectedKey)
            look = nil
        }
    }
    /// The active design, or nil while a custom theme is in use. Everyone starts 3.0 with Clay.
    var look: Look? {
        didSet { remember(look?.rawValue ?? "custom", forKey: Self.lookKey) }
    }
    /// Light, dark or automatic, for the looks. Custom themes bring their own.
    var appearance: Theme.Appearance {
        didSet {
            remember(appearance.rawValue, forKey: Self.appearanceKey)
            applyAppearance()
        }
    }
    /// Kept up to date by the window, so "automatic" follows the Mac.
    var systemIsDark = false

    private static let customKey = "customThemes"
    private static let selectedKey = "selectedTheme"
    private static let lookKey = "look"
    private static let appearanceKey = "lookAppearance"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.customKey),
           let themes = try? JSONDecoder().decode([Theme].self, from: data) {
            customThemes = themes
        }
        let stored = UserDefaults.standard.string(forKey: Self.selectedKey).flatMap(UUID.init(uuidString:))
        selectedID = stored ?? Theme.glassLight.id
        let storedLook = UserDefaults.standard.string(forKey: Self.lookKey)
        look = storedLook == "custom" ? nil : (storedLook.flatMap(Look.init(rawValue:)) ?? .clay)
        appearance = UserDefaults.standard.string(forKey: Self.appearanceKey).flatMap(Theme.Appearance.init(rawValue:)) ?? .system
    }

    /// Screenshots try every look; that must not change the user's own choice.
    private func remember(_ value: String, forKey key: String) {
        guard !Snapshot.isRequested else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    var isDark: Bool {
        switch appearance {
        case .light: false
        case .dark: true
        case .system: systemIsDark
        }
    }

    /// Sets the whole app's appearance, which also covers menus, popovers and the Advanced window.
    func applyAppearance() {
        let wanted = look == nil ? current.appearance : appearance
        NSApp?.appearance = switch wanted {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// Colours and lettering for what's on screen. Projects set to Auto change only the accent.
    func palette(for project: Project?) -> Palette {
        guard let look, hasOwnTheme(project) == false else { return Palette(theme: theme(for: project)) }
        let base = look.palette(dark: isDark)
        guard let project, project.themeKey == Self.autoKey, look != .ink else { return base }
        return base.accented(CodableColor(project.color.color))
    }

    private func hasOwnTheme(_ project: Project?) -> Bool {
        guard let project, let id = UUID(uuidString: project.themeKey) else { return false }
        return allThemes.contains { $0.id == id }
    }

    var allThemes: [Theme] { Theme.presets + customThemes }

    var current: Theme {
        if let look { return look.theme(dark: isDark, appearance: appearance) }
        return allThemes.first { $0.id == selectedID } ?? .glassLight
    }

    /// Edits to a built-in theme are saved as a new custom copy, so presets stay pristine.
    func update(_ theme: Theme) {
        if theme.isBuiltIn {
            var copy = theme
            copy.id = UUID()
            copy.isBuiltIn = false
            copy.name = "\(theme.name) (Custom)"
            customThemes.append(copy)
            selectedID = copy.id
        } else if let index = customThemes.firstIndex(where: { $0.id == theme.id }) {
            customThemes[index] = theme
            look = nil
        }
        save()
    }

    @discardableResult
    func duplicate(_ theme: Theme) -> Theme {
        var copy = theme
        copy.id = UUID()
        copy.isBuiltIn = false
        copy.name = "\(theme.name) Copy"
        customThemes.append(copy)
        selectedID = copy.id
        save()
        return copy
    }

    func delete(_ theme: Theme) {
        guard !theme.isBuiltIn else { return }
        customThemes.removeAll { $0.id == theme.id }
        if selectedID == theme.id { selectedID = Theme.glassLight.id }
        save()
    }

    // MARK: Per-project themes

    static let autoKey = "auto"

    /// The theme a project asks for, or the app theme.
    func theme(for project: Project?) -> Theme {
        guard let project, !project.themeKey.isEmpty else { return current }
        if project.themeKey == Self.autoKey {
            return autoTheme(color: project.color, seed: project.uuid)
        }
        if let id = UUID(uuidString: project.themeKey), let theme = allThemes.first(where: { $0.id == id }) {
            return theme
        }
        return current
    }

    /// The app theme, re-tinted with a project's colour: accent becomes the colour and the
    /// background becomes a soft wash of it. Keeps font, glass, shape and appearance.
    func autoTheme(color: ProjectColor, seed: UUID) -> Theme {
        var theme = current
        if look != nil {
            theme.id = seed
            theme.accent = CodableColor(color.color)
            return theme
        }
        theme.id = seed
        theme.name = "\(color.title) (auto)"
        theme.isBuiltIn = true
        let base = CodableColor(color.color)
        theme.accent = base
        let isDark = theme.appearance == .dark
            || (theme.appearance == .system && NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        theme.backgroundKind = theme.backgroundKind == .image ? .image : .gradient
        theme.backgroundColors = isDark
            ? [Self.mix(base, with: CodableColor(hex: 0x0B0D14), 0.82),
               Self.mix(base, with: CodableColor(hex: 0x0B0D14), 0.68),
               Self.mix(base, with: CodableColor(hex: 0x12101F), 0.88)]
            : [Self.mix(base, with: CodableColor(hex: 0xFFFFFF), 0.86),
               Self.mix(base, with: CodableColor(hex: 0xFFFFFF), 0.93),
               Self.mix(base, with: CodableColor(hex: 0xFFFFFF), 0.78)]
        return theme
    }

    /// Linear blend: `amount` of `other`, the rest of `color`.
    nonisolated static func mix(_ color: CodableColor, with other: CodableColor, _ amount: Double) -> CodableColor {
        let k = min(max(amount, 0), 1)
        return CodableColor(r: color.r * (1 - k) + other.r * k,
                            g: color.g * (1 - k) + other.g * k,
                            b: color.b * (1 - k) + other.b * k)
    }

    // MARK: Import / export (.tidaltheme = JSON)

    func export(_ theme: Theme) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(theme.name).tidaltheme"
        panel.allowedContentTypes = [.json]
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(theme) { try? data.write(to: url) }
    }

    func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json, UTType(filenameExtension: "tidaltheme") ?? .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? Data(contentsOf: url),
              var theme = try? JSONDecoder().decode(Theme.self, from: data) else { return }
        theme.id = UUID()
        theme.isBuiltIn = false
        customThemes.append(theme)
        selectedID = theme.id
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(customThemes) {
            UserDefaults.standard.set(data, forKey: Self.customKey)
        }
    }
}

// MARK: - Background & glass

/// The full-window backdrop: a solid colour, a gradient, or a blurred photo.
struct ThemedBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            switch theme.backgroundKind {
            case .solid:
                (theme.backgroundColors.first?.color ?? .clear)
            case .gradient:
                LinearGradient(
                    colors: theme.backgroundColors.map(\.color),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            case .image:
                if let path = theme.backgroundImagePath, let image = NSImage(contentsOfFile: path) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: theme.backgroundBlur)
                        .overlay(Color.black.opacity(theme.backgroundDim))
                        .clipped()
                } else {
                    (theme.backgroundColors.first?.color ?? .clear)
                }
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Surfaces (cards, panels, popovers). Fluid themes use their glass setting; Crisp themes
    /// draw solid panels with a hairline border and a soft shadow. `.accent` surfaces stay
    /// glassy even in Crisp, for small floating accents.
    @ViewBuilder
    func themedSurface(_ theme: Theme, radius: CGFloat? = nil, interactive: Bool = false,
                       role: Theme.SurfaceRole = .panel) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? theme.cornerRadius, style: .continuous)
        if theme.isCrisp && role != .accent {
            self.modifier(CrispSurface(theme: theme, role: role, shape: shape))
        } else {
            self.modifier(FluidSurface(theme: theme, shape: shape, interactive: interactive))
        }
    }
}

struct CrispSurface: ViewModifier {
    let theme: Theme
    let role: Theme.SurfaceRole
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        let depth = theme.shadowDepth
        let shadowOpacity: Double = (theme.resolvesDark ? 0.45 : 0.12) * depth
        content
            .background(theme.surfaceFill(role), in: shape)
            .overlay(shape.strokeBorder(theme.hairline, lineWidth: CGFloat(theme.borderWidth)))
            .shadow(color: .black.opacity(shadowOpacity * 0.6), radius: CGFloat(1 + 1 * depth), y: 1)
            .shadow(color: .black.opacity(shadowOpacity * 0.4), radius: CGFloat(10 * depth), y: CGFloat(4 * depth))
    }
}

struct FluidSurface: ViewModifier {
    let theme: Theme
    let shape: RoundedRectangle
    let interactive: Bool

    func body(content: Content) -> some View {
        switch theme.glass {
        case .off:
            content
                .background(theme.surfaceFill(.panel).opacity(0.92), in: shape)
                .overlay(shape.strokeBorder(theme.hairline, lineWidth: CGFloat(theme.borderWidth)))
        case .subtle:
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.06)))
        case .full:
            if interactive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        }
    }
}
