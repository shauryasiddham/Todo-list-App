import SwiftUI

/// "Theme" choices for a project: the app theme, auto-from-colour, or any saved theme.
struct ProjectThemeMenuItems: View {
    let project: Project

    @Environment(ThemeStore.self) private var themes

    var body: some View {
        Button { set("") } label: { item("App theme", key: "") }
        Button { set(ThemeStore.autoKey) } label: { item("Auto from project colour", key: ThemeStore.autoKey) }
        Divider()
        ForEach(themes.allThemes) { theme in
            Button { set(theme.id.uuidString) } label: { item(theme.name, key: theme.id.uuidString) }
        }
    }

    private func item(_ title: String, key: String) -> some View {
        Label(title, systemImage: project.themeKey == key ? "checkmark" : "paintpalette")
    }

    private func set(_ key: String) {
        withAnimation(.easeInOut(duration: 0.6)) { project.themeKey = key }
    }
}

/// Swatch row used in the project editor.
struct ProjectThemePicker: View {
    @Binding var themeKey: String
    let color: ProjectColor

    @Environment(ThemeStore.self) private var themes

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                swatch(key: "", title: "App", colors: themes.current.backgroundColors.map(\.color), accent: themes.current.accentColor)
                let auto = themes.autoTheme(color: color, seed: UUID())
                swatch(key: ThemeStore.autoKey, title: "Auto", colors: auto.backgroundColors.map(\.color), accent: auto.accentColor)
                ForEach(themes.allThemes) { theme in
                    swatch(key: theme.id.uuidString, title: theme.name,
                           colors: theme.backgroundColors.map(\.color), accent: theme.accentColor)
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.never)
    }

    private func swatch(key: String, title: String, colors: [Color], accent: Color) -> some View {
        let selected = themeKey == key
        return VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: colors.isEmpty ? [.gray] : colors,
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(accent).frame(width: 10, height: 10)
            }
            .frame(width: 52, height: 36)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? accent : Color.primary.opacity(0.12),
                                                                    lineWidth: selected ? 2 : 1))
            Text(title).font(.caption2).lineLimit(1).frame(width: 56)
        }
        .onTapGesture { withAnimation(.tidal) { themeKey = key } }
    }
}
