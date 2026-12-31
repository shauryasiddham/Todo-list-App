import SwiftData
import SwiftUI
import TidalCore

/// Advanced → Design: sections, highlights, cards, sidebar and page, adjusted live.
struct DesignSettings: View {
    @Environment(DesignStore.self) private var store
    @Environment(\.palette) private var p
    @State private var styleName = ""
    @State private var naming = false

    var body: some View {
        VStack(spacing: 0) {
            DesignPreview().padding([.horizontal, .top], 20)
            Form {
                startSection
                sections
                highlights
                cards
                sidebar
                page
                Section {
                    Button("Reset everything") { store.apply(.standard) }.disabled(store.prefs == .standard)
                }
            }
            .formStyle(.grouped)
        }
        .alert("Save this design", isPresented: $naming) {
            TextField("Name", text: $styleName)
            Button("Save") { store.saveStyle(named: styleName.trimmingCharacters(in: .whitespaces)) }
                .disabled(styleName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A design with the same name is replaced.")
        }
    }

    // MARK: Starting points

    private var startSection: some View {
        Section {
            LabeledContent("Start from") {
                HStack(spacing: 8) {
                    ForEach(DesignStart.allCases) { start in
                        Toggle(start.title, isOn: Binding(get: { store.start == start }, set: { _ in store.apply(start.prefs) }))
                            .toggleStyle(.button)
                    }
                }
            }
            ForEach(store.styles) { style in
                LabeledContent(style.name) {
                    HStack(spacing: 8) {
                        Button("Use") { store.apply(style.prefs) }.disabled(style.prefs == store.prefs)
                        Button("Delete", role: .destructive) { store.deleteStyle(style) }
                    }
                }
            }
            HStack {
                Button("Save as my style…") {
                    styleName = ""
                    naming = true
                }
                Spacer()
                if store.previous != nil { Button("Undo last switch") { store.undo() } }
            }
        } footer: {
            Text("Switching replaces the settings below. Save yours first to keep them.")
        }
    }

    // MARK: Groups

    private var sections: some View {
        Section {
            Picker("Style", selection: bind(\.sectionStyle)) {
                Text("None").tag(DesignPrefs.SectionStyle.none)
                Text("Line").tag(DesignPrefs.SectionStyle.line)
                Text("Panel").tag(DesignPrefs.SectionStyle.panel)
                Text("Outlined").tag(DesignPrefs.SectionStyle.outlined)
            }
            .pickerStyle(.segmented)
            percent("Background", \.sectionFill).disabled(store.prefs.sectionStyle != .panel)
            percent("Border", \.sectionBorder).disabled(store.prefs.sectionStyle == .none)
            Group {
                points("Corners", \.sectionRadius, DesignPrefs.radiusRange)
                points("Space inside", \.sectionPadding, DesignPrefs.paddingRange)
                Toggle("Header strip", isOn: bind(\.headerStrip))
            }
            .disabled(!store.prefs.framesSections)
            points("Space between", \.sectionGap, DesignPrefs.gapRange)
            Toggle("Task count", isOn: bind(\.showCount))
        } header: { header("Sections", .sections) }
    }

    private var highlights: some View {
        Section {
            Picker("When you point at a task", selection: bind(\.hoverStyle)) {
                Text("Tint").tag(DesignPrefs.HoverStyle.tint)
                Text("Edge").tag(DesignPrefs.HoverStyle.edge)
                Text("Lift").tag(DesignPrefs.HoverStyle.lift)
                Text("All").tag(DesignPrefs.HoverStyle.all)
            }
            .pickerStyle(.segmented)
            percent("Hover strength", \.hoverStrength)
            percent("Selected strength", \.selectedStrength)
            Picker("Colour", selection: bind(\.highlightColor)) {
                Text("Accent").tag(DesignPrefs.HighlightColor.accent)
                Text("Priority").tag(DesignPrefs.HighlightColor.priority)
                Text("Project").tag(DesignPrefs.HighlightColor.project)
                Text("My own").tag(DesignPrefs.HighlightColor.custom)
            }
            .pickerStyle(.segmented)
            if store.prefs.highlightColor == .custom {
                ColorPicker("My colour", selection: Binding(
                    get: { CodableColor(store.prefs.customHighlight).color },
                    set: { store.prefs.customHighlight = CodableColor($0).rgb }), supportsOpacity: false)
            }
        } header: { header("Highlights", .highlights) }
    }

    private var cards: some View {
        Section {
            Picker("Style", selection: bind(\.cardStyle)) {
                Text("Separate").tag(DesignPrefs.CardStyle.separate)
                Text("Joined rows").tag(DesignPrefs.CardStyle.joined)
            }
            .pickerStyle(.segmented)
            percent("Opacity", \.cardOpacity)
            points("Border width", \.cardBorderWidth, DesignPrefs.borderWidthRange, step: 0.5)
            percent("Border strength", \.cardBorder)
            percent("Shadow", \.cardShadow)
            points("Space between", \.cardGap, DesignPrefs.cardGapRange).disabled(store.prefs.cardStyle == .joined)
            points("Priority strip", \.priorityStrip, DesignPrefs.stripRange)
            percent("Project colour", \.projectTint)
            Toggle("Always show details", isOn: bind(\.alwaysShowDetails))
        } header: { header("Cards", .cards) }
    }

    private var sidebar: some View {
        Section {
            Picker("Style", selection: bind(\.sidebarStyle)) {
                Text("Plain").tag(DesignPrefs.SidebarStyle.plain)
                Text("Panel").tag(DesignPrefs.SidebarStyle.panel)
                Text("Floating").tag(DesignPrefs.SidebarStyle.floating)
            }
            .pickerStyle(.segmented)
            percent("Background", \.sidebarFill).disabled(store.prefs.sidebarStyle == .plain)
            Picker("Current page", selection: bind(\.sidebarHighlight)) {
                Text("Bold text").tag(DesignPrefs.SidebarHighlight.text)
                Text("Filled").tag(DesignPrefs.SidebarHighlight.fill)
                Text("Side bar").tag(DesignPrefs.SidebarHighlight.bar)
            }
            .pickerStyle(.segmented)
            Toggle("Edge", isOn: bind(\.sidebarDivider))
            Toggle("Icons", isOn: bind(\.sidebarIcons))
            Toggle("Project colours", isOn: bind(\.sidebarDots))
            Toggle("Headings", isOn: bind(\.sidebarHeadings))
        } header: { header("Sidebar", .sidebar) }
    }

    private var page: some View {
        Section {
            percent("Background tint", \.pageTint)
            percent("See-through window", \.seeThrough, DesignPrefs.seeThroughRange)
        } header: { header("Page", .page) } footer: {
            Text("Text is kept readable: strong settings darken or lighten it, and ease off highlights, when needed.")
        }
    }

    // MARK: Pieces

    private func bind<T>(_ keyPath: WritableKeyPath<DesignPrefs, T>) -> Binding<T> {
        Binding(get: { store.prefs[keyPath: keyPath] }, set: { store.prefs[keyPath: keyPath] = $0 })
    }

    private func percent(_ title: String, _ keyPath: WritableKeyPath<DesignPrefs, Double>,
                         _ range: ClosedRange<Double> = 0...1) -> some View {
        slider(title, keyPath, range, step: 0.05, value: "\(Int((store.prefs[keyPath: keyPath] * 100).rounded()))%")
    }

    private func points(_ title: String, _ keyPath: WritableKeyPath<DesignPrefs, Double>,
                        _ range: ClosedRange<Double>, step: Double = 1) -> some View {
        slider(title, keyPath, range, step: step, value: store.prefs[keyPath: keyPath].formatted(.number.precision(.fractionLength(0...1))))
    }

    private func slider(_ title: String, _ keyPath: WritableKeyPath<DesignPrefs, Double>,
                        _ range: ClosedRange<Double>, step: Double, value: String) -> some View {
        // Rounded here rather than with the slider's own step, which would draw a tick for every stop.
        let binding = Binding<Double>(
            get: { store.prefs[keyPath: keyPath] },
            set: { store.prefs[keyPath: keyPath] = min(max(($0 / step).rounded() * step, range.lowerBound), range.upperBound) })
        return LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: binding, in: range).frame(width: 220).accessibilityLabel(title)
                Text(value).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            }
        }
    }

    private func header(_ title: String, _ group: DesignPrefs.Group) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button("Reset") {
                var new = store.prefs
                new.reset(group)
                withAnimation(.easeInOut(duration: 0.25)) { store.prefs = new }
            }
            .buttonStyle(.borderless)
            .font(.caption)
        }
    }
}

/// The real sidebar rows, sections and cards with sample tasks, so it always matches the app.
struct DesignPreview: View {
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @State private var app: AppState = {
        let state = AppState()
        state.isPreview = true
        return state
    }()

    private static let sample = PreviewSample()

    var body: some View {
        let tasks = Self.sample.tasks
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                SidebarRow(title: "Today", symbol: Destination.today.outline, selected: true) {}
                SidebarRow(title: "Upcoming", symbol: Destination.upcoming.outline, selected: false) {}
                SidebarRow(title: "School", dot: ProjectColor.blue.color, selected: false) {}
                SidebarRow(title: "Fitness", dot: ProjectColor.green.color, selected: false) {}
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 150)
            .modifier(SidebarSurface())
            VStack(alignment: .leading, spacing: 0) {
                GroupHeading(title: "Today", count: tasks.count)
                CardStack(tasks: tasks, place: .today)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14 - min(p.design.sectionGap, 24))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(height: 226)
        .background { if p.usesThemeBackground { ThemedBackground() } else { p.page } }
        .clipShape(.rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(p.edge) }
        .environment(app)
        .modelContext(Self.sample.container.mainContext)
        .onAppear { app.selectedTaskID = tasks.last?.persistentModelID }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preview")
    }
}

/// Three made-up tasks in a database of their own, never mixed with real ones.
@MainActor
private final class PreviewSample {
    let container = TidalStore.makeTemporaryContainer()
    let tasks: [TaskItem]

    init() {
        let context = container.mainContext
        let school = Project(name: "School", color: .blue), fitness = Project(name: "Fitness", color: .green)
        context.insert(school)
        context.insert(fitness)
        let today = Calendar.current.startOfDay(for: .now)
        let evening = Calendar.current.date(bySettingHour: 23, minute: 0, second: 0, of: today) ?? today
        tasks = [
            TaskItem(title: "Finish the lab report", project: school, dueDate: today, priority: 1),
            TaskItem(title: "Push day", project: fitness, dueDate: evening, hasTime: true, priority: 3),
            TaskItem(title: "Read chapter 4", project: school, dueDate: today, priority: 4),
        ]
        for task in tasks { context.insert(task) }
    }
}
