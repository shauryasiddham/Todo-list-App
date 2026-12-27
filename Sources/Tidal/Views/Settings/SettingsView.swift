import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The Advanced window: the Design tab, plus every control from before 3.0.
struct SettingsView: View {
    @Environment(ThemeStore.self) private var themes
    @Environment(LayoutStore.self) private var layouts
    @Environment(DesignStore.self) private var designs
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(themes.look.map { "You’re using \($0.title). Design and Sizes adjust it. Picking a theme replaces it." }
                     ?? "You’re using a custom theme.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                if themes.look == nil {
                    Button("Back to Clay") { themes.look = .clay }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            tabs
        }
        .frame(width: 760, height: 740)
        .environment(\.palette, themes.palette(for: nil).designed(by: designs.prefs, highContrast: contrast == .increased))
        .environment(\.theme, themes.current)
        .environment(\.layout, themes.look == nil ? layouts.prefs : layouts.lookPrefs)
        .tint(themes.current.accentColor)
        .onChange(of: themes.look) { themes.applyAppearance() }
        .onChange(of: themes.selectedID) { themes.applyAppearance() }
    }

    private var tabs: some View {
        TabView {
            Tab("Design", systemImage: "square.split.2x1") { DesignSettings() }
            Tab("Themes", systemImage: "paintpalette") { ThemeSettings() }
            Tab("Sizes", systemImage: "arrow.up.left.and.arrow.down.right") { SizesSettings() }
            Tab("Views", systemImage: "list.bullet.rectangle") { ViewSettings() }
            Tab("Sidebar", systemImage: "sidebar.left") { SidebarSettings() }
            Tab("Effects", systemImage: "sparkles") { EffectsSettings() }
            Tab("Productivity", systemImage: "flame") { ProductivitySettings() }
            Tab("Updates", systemImage: "arrow.down.circle") { UpdateSettings() }
        }
    }
}

// MARK: - Themes

struct ThemeSettings: View {
    @Environment(ThemeStore.self) private var store

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Theme gallery
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(store.allThemes) { theme in
                        ThemeSwatch(theme: theme, selected: theme.id == store.selectedID)
                            .onTapGesture { withAnimation(.tidal) { store.selectedID = theme.id } }
                            .contextMenu {
                                Button("Duplicate") { store.duplicate(theme) }
                                Button("Export…") { store.export(theme) }
                                if !theme.isBuiltIn {
                                    Button("Delete", role: .destructive) { store.delete(theme) }
                                }
                            }
                    }
                    HStack {
                        Button("New from current") { store.duplicate(store.current) }
                        Button("Import…") { store.importTheme() }
                    }
                    .controlSize(.small)
                    .padding(.top, 6)
                }
                .padding(14)
            }
            .frame(width: 210)
            .background(Color.primary.opacity(0.03))

            ThemeEditor(theme: store.current) { store.update($0) }
        }
    }
}

struct ThemeSwatch: View {
    let theme: Theme
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: theme.backgroundColors.map(\.color), startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(theme.accent.color).frame(width: 12, height: 12)
            }
            .frame(width: 44, height: 32)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
            VStack(alignment: .leading, spacing: 1) {
                Text(theme.name).font(.system(size: 12, weight: .semibold, design: theme.font.design))
                Text(theme.isBuiltIn ? "Built-in" : "Custom").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? theme.accent.color.opacity(0.18) : .clear))
        .contentShape(.rect)
    }
}

/// Edits a theme live. Changing a built-in theme saves a custom copy automatically.
struct ThemeEditor: View {
    let theme: Theme
    let save: (Theme) -> Void

    private func binding<T>(_ keyPath: WritableKeyPath<Theme, T>) -> Binding<T> {
        Binding(
            get: { theme[keyPath: keyPath] },
            set: { value in
                var copy = theme
                copy[keyPath: keyPath] = value
                save(copy)
            }
        )
    }

    private func colorBinding(_ index: Int) -> Binding<Color> {
        Binding(
            get: { index < theme.backgroundColors.count ? theme.backgroundColors[index].color : .white },
            set: { value in
                var copy = theme
                while copy.backgroundColors.count <= index { copy.backgroundColors.append(CodableColor(hex: 0xFFFFFF)) }
                copy.backgroundColors[index] = CodableColor(value)
                save(copy)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                ThemePreview(theme: theme)
                    .frame(height: 150)
                    .listRowInsets(EdgeInsets())
                if !theme.isBuiltIn {
                    TextField("Name", text: binding(\.name))
                } else {
                    Text("Editing a built-in theme saves your changes as a new custom theme.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Style") {
                Picker("Style", selection: binding(\.style)) {
                    ForEach(Theme.Style.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(theme.isCrisp
                     ? "Crisp: solid panels, hairline borders, soft shadows. Glass only on floating accents."
                     : "Fluid: translucent glass surfaces that let the background through.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Colours") {
                Picker("Appearance", selection: binding(\.appearance)) {
                    ForEach(Theme.Appearance.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                ColorPicker("Accent", selection: Binding(
                    get: { theme.accentColor },
                    set: { var c = theme; c.accent = CodableColor($0); save(c) }
                ), supportsOpacity: false)
            }

            Section("Background") {
                Picker("Style", selection: binding(\.backgroundKind)) {
                    ForEach(Theme.BackgroundKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                switch theme.backgroundKind {
                case .solid:
                    ColorPicker("Colour", selection: colorBinding(0), supportsOpacity: false)
                case .gradient:
                    ColorPicker("Start", selection: colorBinding(0), supportsOpacity: false)
                    ColorPicker("Middle", selection: colorBinding(1), supportsOpacity: false)
                    if theme.backgroundColors.count > 2 {
                        ColorPicker("End", selection: colorBinding(2), supportsOpacity: false)
                        Button("Use two colours") {
                            var c = theme; c.backgroundColors = Array(c.backgroundColors.prefix(2)); save(c)
                        }
                    } else {
                        Button("Add a third colour") {
                            var c = theme; c.backgroundColors.append(CodableColor(hex: 0xFDF2F8)); save(c)
                        }
                    }
                case .image:
                    HStack {
                        Text(theme.backgroundImagePath.map { ($0 as NSString).lastPathComponent } ?? "No image")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Choose…", action: chooseImage)
                    }
                    Slider(value: binding(\.backgroundBlur), in: 0...60) { Text("Blur") }
                    Slider(value: binding(\.backgroundDim), in: 0...0.7) { Text("Dim") }
                }
            }

            Section("Material & shape") {
                Picker("Glass", selection: binding(\.glass)) {
                    ForEach(Theme.Glass.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Slider(value: binding(\.cornerRadius), in: 0...24, step: 1) {
                    Text("Corner radius")
                } minimumValueLabel: { Image(systemName: "square") } maximumValueLabel: { Image(systemName: "circle") }
                Picker("Density", selection: binding(\.density)) {
                    ForEach(Theme.Density.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section("Surfaces & borders") {
                optionalColorRow("Sidebar", \.sidebarColor, fallback: theme.surfaceFill(.sidebar))
                optionalColorRow("Cards", \.cardColor, fallback: theme.surfaceFill(.card))
                optionalColorRow("Panels", \.panelColor, fallback: theme.surfaceFill(.panel))
                Slider(value: binding(\.surfaceOpacity), in: 0.5...1) { Text("Surface opacity") }
                Slider(value: binding(\.borderWidth), in: 0...2, step: 0.5) { Text("Border width") }
                optionalColorRow("Border colour", \.borderColor, fallback: theme.resolvesDark ? .white : .black)
                Slider(value: binding(\.borderOpacity), in: 0...0.4) { Text("Border strength") }
                Slider(value: binding(\.shadowDepth), in: 0...1) { Text("Shadow depth") }
            }

            Section("Motion") {
                Slider(value: binding(\.motionSpeed), in: 0.5...2) {
                    Text("Speed")
                } minimumValueLabel: { Text("Relaxed").font(.caption) } maximumValueLabel: { Text("Snappy").font(.caption) }
                Slider(value: binding(\.motionBounce), in: 0...0.4) {
                    Text("Bounce")
                } minimumValueLabel: { Text("Solid").font(.caption) } maximumValueLabel: { Text("Springy").font(.caption) }
                Toggle("Reduce motion", isOn: binding(\.reduceMotion))
                MotionPreview(animation: theme.spring, accent: theme.accentColor)
            }

            Section("Typography") {
                Picker("Heading font", selection: binding(\.headingFont)) {
                    ForEach(Theme.FontChoice.allCases) { f in
                        Text(f.title).font(.system(size: 13, design: f.design)).tag(f)
                    }
                }
                Picker("Heading weight", selection: binding(\.headingWeight)) {
                    ForEach(Theme.HeadingWeight.allCases) { Text($0.title).tag($0) }
                }
                Picker("Body font", selection: binding(\.font)) {
                    ForEach(Theme.FontChoice.allCases) { f in
                        Text(f.title).font(.system(size: 13, design: f.design)).tag(f)
                    }
                }
                Slider(value: binding(\.textScale), in: 0.85...1.3, step: 0.05) {
                    Text("Text size")
                } minimumValueLabel: { Image(systemName: "textformat.size.smaller") }
                  maximumValueLabel: { Image(systemName: "textformat.size.larger") }
                Slider(value: binding(\.letterSpacing), in: -0.5...1.5, step: 0.1) { Text("Letter spacing") }
                Slider(value: binding(\.lineSpacing), in: 0...8, step: 1) { Text("Line spacing") }
                Text("The quick brown fox")
                    .font(theme.heading(18))
                    .tracking(CGFloat(theme.letterSpacing))
                Text("Jumps over the lazy dog — 1,234 tasks done.")
                    .font(theme.scaled(13))
                    .tracking(CGFloat(theme.letterSpacing))
                    .lineSpacing(CGFloat(theme.lineSpacing))
            }
        }
        .formStyle(.grouped)
    }

    /// Colour picker for an optional colour, with an "Auto" switch.
    @ViewBuilder
    private func optionalColorRow(_ title: String, _ keyPath: WritableKeyPath<Theme, CodableColor?>,
                                  fallback: Color) -> some View {
        let isAuto = theme[keyPath: keyPath] == nil
        HStack {
            Text(title)
            Spacer()
            Toggle("Auto", isOn: Binding(
                get: { isAuto },
                set: { auto in
                    var copy = theme
                    copy[keyPath: keyPath] = auto ? nil : CodableColor(fallback)
                    save(copy)
                }
            ))
            .toggleStyle(.checkbox)
            ColorPicker("", selection: Binding(
                get: { theme[keyPath: keyPath]?.color ?? fallback },
                set: { value in
                    var copy = theme
                    copy[keyPath: keyPath] = CodableColor(value)
                    save(copy)
                }
            ), supportsOpacity: false)
            .labelsHidden()
            .disabled(isAuto)
        }
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Copy into Application Support so the theme keeps working if the original moves.
        let dir = URL.applicationSupportDirectory.appending(path: "Tidal/Backgrounds", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appending(path: UUID().uuidString + "." + url.pathExtension)
        try? FileManager.default.copyItem(at: url, to: dest)
        var c = theme
        c.backgroundImagePath = FileManager.default.fileExists(atPath: dest.path) ? dest.path : url.path
        save(c)
    }
}

/// A miniature, live mock of the app in the edited theme.
struct ThemePreview: View {
    let theme: Theme

    var body: some View {
        ZStack {
            ThemedBackground()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(["Inbox", "Today", "Upcoming"], id: \.self) { item in
                        HStack(spacing: 6) {
                            Circle().fill(theme.accentColor.opacity(item == "Today" ? 1 : 0.35)).frame(width: 7, height: 7)
                            Text(item).font(theme.scaled(11))
                        }
                    }
                    Spacer()
                }
                .padding(10)
                .frame(width: 100)
                .themedSurface(theme)

                VStack(alignment: .leading, spacing: theme.density.rowPadding) {
                    Text("Today").font(theme.scaled(16, .bold))
                    ForEach(Array(zip([1, 2, 4], ["Design review", "Call mom", "Water plants"])), id: \.1) { p, title in
                        HStack(spacing: 8) {
                            Circle().strokeBorder(Priority.color(p), lineWidth: 1.5).frame(width: 13, height: 13)
                            Text(title).font(theme.scaled(12))
                            Spacer()
                            Text("Today").font(theme.scaled(10)).foregroundStyle(.green)
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .themedSurface(theme)
            }
            .padding(12)
        }
        .environment(\.theme, theme)
        .environment(\.colorScheme, theme.appearance.colorScheme ?? .light)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Views

struct ViewSettings: View {
    @AppStorage(Prefs.showDescription) private var showDescription = true
    @AppStorage(Prefs.showProject) private var showProject = true
    @AppStorage(Prefs.showSubtaskCount) private var showSubtaskCount = true
    @AppStorage(Prefs.showCommentCount) private var showCommentCount = true
    @AppStorage(Prefs.defaultViewModeKey) private var defaultViewMode = ViewMode.list.rawValue
    @AppStorage(Prefs.startPage) private var startPage = "today"

    var body: some View {
        Form {
            Section("Task rows show") {
                Toggle("Description preview", isOn: $showDescription)
                Toggle("Project name", isOn: $showProject)
                Toggle("Sub-task progress", isOn: $showSubtaskCount)
                Toggle("Comment count", isOn: $showCommentCount)
            }
            Section("Defaults") {
                Picker("New projects open as", selection: $defaultViewMode) {
                    ForEach(ViewMode.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Start page", selection: $startPage) {
                    Text("Inbox").tag("inbox")
                    Text("Today").tag("today")
                    Text("Upcoming").tag("upcoming")
                }
            }
            Section("Keyboard") {
                LabeledContent("Quick add", value: "⌘N or Q")
                LabeledContent("Search", value: "⌘K")
                LabeledContent("Go to Inbox / Today / Upcoming", value: "⌘1 / ⌘2 / ⌘3")
                LabeledContent("On a hovered task", value: "1–4 priority · T today · M tomorrow · E edit · Space done · ⌫ delete")
                LabeledContent("List ↔ Board", value: "⇧⌘B")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Sidebar

struct SidebarSettings: View {
    @AppStorage(Prefs.sidebarOrder) private var orderRaw = ""
    @AppStorage(Prefs.sidebarHidden) private var hiddenRaw = ""

    var body: some View {
        let order = SidebarBlock.ordered(from: orderRaw)
        let hidden = SidebarBlock.hidden(from: hiddenRaw)

        Form {
            Section {
                List {
                    ForEach(order) { block in
                        HStack {
                            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                            Text(block.title)
                            Spacer()
                            Toggle("Show", isOn: Binding(
                                get: { !hidden.contains(block) },
                                set: { show in
                                    var h = hidden
                                    if show { h.remove(block) } else { h.insert(block) }
                                    hiddenRaw = SidebarBlock.encode(h)
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                    }
                    .onMove { from, to in
                        var o = order
                        o.move(fromOffsets: from, toOffset: to)
                        orderRaw = SidebarBlock.encode(o)
                    }
                }
                .frame(height: 260)
            } header: {
                Text("Drag to reorder. Switch off what you don’t use.")
            }
            Button("Reset sidebar") {
                orderRaw = ""
                hiddenRaw = ""
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Effects

struct EffectsSettings: View {
    @AppStorage(Prefs.completionEffect) private var effect = CompletionEffect.none.rawValue
    @AppStorage(Prefs.completionSound) private var sound = CompletionSound.pop.rawValue
    @AppStorage(Prefs.haptics) private var haptics = true
    @AppStorage(Prefs.celebrateGoal) private var celebrate = false
    @AppStorage(Prefs.completionDelay) private var delay = 0.8

    var body: some View {
        Form {
            Section("When you complete a task") {
                Picker("Effect", selection: $effect) {
                    ForEach(CompletionEffect.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Sound", selection: $sound) {
                    ForEach(CompletionSound.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .onChange(of: sound) { _, new in
                    if let s = CompletionSound(rawValue: new) { Feedback.preview(s) }
                }
                Toggle("Trackpad haptic", isOn: $haptics)
                LabeledContent("Linger before leaving") {
                    HStack {
                        Slider(value: $delay, in: 0...2.5, step: 0.1).frame(width: 200)
                        Text(delay == 0 ? "Instant" : String(format: "%.1fs", delay))
                            .monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                    }
                }
                Text("Click a lingering task again to undo.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Celebrations") {
                Toggle("Confetti when you hit your daily goal", isOn: $celebrate)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Productivity

struct ProductivitySettings: View {
    @AppStorage(Prefs.karmaEnabled) private var enabled = true
    @AppStorage(Prefs.dailyGoal) private var dailyGoal = 5
    @AppStorage(Prefs.weeklyGoal) private var weeklyGoal = 25
    @State private var daysOff = Prefs.daysOffValue

    private let weekdays: [(Int, String)] = [(2, "Mon"), (3, "Tue"), (4, "Wed"), (5, "Thu"), (6, "Fri"), (7, "Sat"), (1, "Sun")]

    var body: some View {
        Form {
            Section {
                Toggle("Show Karma & goals", isOn: $enabled)
                Stepper("Daily goal: \(dailyGoal) tasks", value: $dailyGoal, in: 1...50)
                Stepper("Weekly goal: \(weeklyGoal) tasks", value: $weeklyGoal, in: 1...300, step: 5)
            }
            Section("Days off (they don’t break your streak)") {
                HStack {
                    ForEach(weekdays, id: \.0) { day, name in
                        Toggle(name, isOn: Binding(
                            get: { daysOff.contains(day) },
                            set: { on in
                                if on { daysOff.insert(day) } else { daysOff.remove(day) }
                                Prefs.setDaysOff(daysOff)
                            }
                        ))
                        .toggleStyle(.button)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Updates

struct UpdateSettings: View {
    @Environment(Updater.self) private var updater
    @AppStorage(Prefs.autoUpdates) private var autoUpdates = true

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: updater.currentVersion.description)
                Toggle("Check for updates automatically", isOn: $autoUpdates)
                    .onChange(of: autoUpdates) { _, on in
                        if on { updater.startAutomaticChecks() } else { updater.stopAutomaticChecks() }
                    }
                HStack {
                    if let last = updater.lastChecked {
                        Text("Last checked \(last.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary)
                    } else {
                        Text("Never checked").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Now") { Task { await updater.check(userInitiated: true) } }
                        .disabled(updater.phase == .checking)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// A check circle that fills and pops with the theme's spring, to feel the motion settings.
struct MotionPreview: View {
    let animation: Animation
    let accent: Color
    @State private var on = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().strokeBorder(accent, lineWidth: 2)
                Circle().fill(accent).scaleEffect(on ? 1 : 0.15).opacity(on ? 1 : 0)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.4)
            }
            .frame(width: 24, height: 24)
            RoundedRectangle(cornerRadius: 4)
                .fill(accent.opacity(0.25))
                .frame(width: on ? 160 : 40, height: 8)
            Spacer()
            Button("Preview") { withAnimation(animation) { on.toggle() } }
        }
        .padding(.vertical, 4)
    }
}
