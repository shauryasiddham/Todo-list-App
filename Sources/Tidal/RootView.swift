import AppKit
import Combine
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(ThemeStore.self) private var themes
    @Environment(LayoutStore.self) private var layouts
    @Environment(DesignStore.self) private var designs
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(Updater.self) private var updater
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Prefs.startPage) private var startPage = "today"
    @AppStorage(Prefs.openStyle) private var openStyle: OpenStyle = .grow

    @State private var today = Calendar.current.startOfDay(for: .now)
    @State private var didStart = false

    var body: some View {
        let project = currentProject
        let palette = themes.palette(for: project).designed(by: designs.prefs, highContrast: contrast == .increased)
        let theme = themes.theme(for: project)
        let layout = themes.look == nil ? layouts.prefs : layouts.lookPrefs

        window(palette)
            .modifier(Sheets(defaults: quickAddDefaults))
            .background { background(palette) }
            .environment(\.palette, palette)
            .environment(\.theme, theme)
            .environment(\.layout, layout)
            .tint(palette.tint)
            .onChange(of: theme, initial: true) { applyMotion(theme) }
            .onChange(of: reduceMotion) { applyMotion(theme) }
            .onChange(of: colorScheme, initial: true) { _, new in themes.systemIsDark = new == .dark }
            .onChange(of: app.destination) { app.flushPending(in: context) }
            .onAppear(perform: start)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                today = Calendar.current.startOfDay(for: .now)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                app.flushPending(in: context)
                app.removeHidden(in: context)
                try? context.save()
            }
    }

    private func applyMotion(_ theme: Theme) {
        Motion.apply(theme, isLook: themes.look != nil, reduceMotion: reduceMotion)
    }

    private func start() {
        context.undoManager = undoManager
        KeyMonitor.shared.install(app: app, context: context)
        guard !didStart else { return }
        didStart = true
        themes.applyAppearance()
        // A clicked reminder may already have picked where to go.
        guard app.detailTaskID == nil, app.revealingTaskID == nil else { return }
        switch startPage {
        case "inbox": app.destination = .inbox
        case "upcoming": app.destination = .upcoming
        default: app.destination = .today
        }
    }

    // MARK: Window

    private func window(_ p: Palette) -> some View {
        HStack(spacing: 0) {
            if app.showSidebar {
                SidebarView(today: today).transition(.move(edge: .leading).combined(with: .opacity))
            }
            page
                .id(app.destination)
                .transition(.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { banner }
                .overlay(alignment: .bottom) { ToastView() }
            if let task = openTask, presentation(of: task) == .beside {
                SidePanel(task: task).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .overlay {
            if let task = openTask, presentation(of: task) == .popup { PopupPanel(task: task).transition(.opacity) }
        }
        .overlay {
            if app.showGoalCelebration { GoalCelebration(accent: p.tint) { app.showGoalCelebration = false } }
        }
        .animation(.easeOut(duration: 0.2), value: app.destination)
        .clipped()
        .ignoresSafeArea(edges: .top)
    }

    @ViewBuilder
    private func background(_ p: Palette) -> some View {
        let clear = p.design.seeThrough
        ZStack {
            if clear > 0 { WindowBlur() }
            if p.usesThemeBackground {
                ThemedBackground().overlay(p.tint.opacity(p.design.pageAmount)).opacity(1 - clear)
            } else {
                p.page.opacity(1 - clear)
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var banner: some View {
        if updater.bannerVisible {
            UpdateBanner()
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var page: some View {
        switch app.destination {
        case .inbox: if let inbox = TidalStore.inbox(in: context) { ProjectPage(project: inbox) }
        case .today: TodayPage(today: today)
        case .upcoming: UpcomingPage(today: today)
        case .completed: CompletedPage()
        case .archived: ArchivedPage()
        case .progress: ProgressPage()
        case .settings: SettingsPage()
        case .project:
            if let project = currentProject {
                ProjectPage(project: project)
            } else {
                Page { EmptyNote(title: "This project is gone.", message: "It may have been deleted.") }
            }
        }
    }

    // MARK: State

    private var currentProject: Project? {
        switch app.destination {
        case .inbox: return TidalStore.inbox(in: context)
        case .project(let id):
            guard let project = context.model(for: id) as? Project, !project.isDeleted else { return nil }
            return project
        default: return nil
        }
    }

    private var openTask: TaskItem? {
        guard let id = app.detailTaskID, let task = context.model(for: id) as? TaskItem,
              !task.isDeleted, app.isVisible(task) else { return nil }
        return task
    }

    /// Growing in place needs a card on the page; anything else falls back to the pop-up.
    private func presentation(of task: TaskItem) -> OpenStyle {
        guard openStyle == .grow else { return openStyle }
        let onBoard = currentProject?.viewMode == .board
        return app.visibleTaskIDs.contains(task.persistentModelID) && !onBoard ? .grow : .popup
    }

    private var quickAddDefaults: ComposerDefaults {
        app.destination == .today ? ComposerDefaults(dueDate: today) : ComposerDefaults(project: currentProject)
    }
}

/// Blurs whatever is behind the window.
struct WindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Panels

struct SidePanel: View {
    let task: TaskItem
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView {
            TaskDetailView(task: task, showsTitle: true)
                .padding(.horizontal, 26)
                .padding(.top, 62)
                .padding(.bottom, 60)
        }
        .id(task.persistentModelID)
        .frame(width: 360)
        .overlay(alignment: .leading) { Rectangle().fill(p.edge).frame(width: 1) }
    }
}

struct PopupPanel: View {
    let task: TaskItem
    @Environment(AppState.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.layout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        ZStack {
            Color.black.opacity(p.dark ? 0.42 : 0.24)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { app.closeTask() }
                .accessibilityLabel("Close task")
                .accessibilityAddTraits(.isButton)
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .frame(width: layout.detailWidth)
            .frame(maxHeight: layout.detailHeight)
            .fixedSize(horizontal: false, vertical: true)
            .background(p.card.color, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(p.edge))
            .shadow(color: .black.opacity(0.26), radius: 40, y: 20)
            .scaleEffect(arrived || reduceMotion ? 1 : 0.96)
            .padding(24)
        }
        .onAppear { withAnimation(.tidal) { arrived = true } }
        .accessibilityAddTraits(.isModal)
    }

    private var content: some View {
        TaskDetailView(task: task, showsTitle: true)
            .id(task.persistentModelID)
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
    }
}

struct ToastView: View {
    @Environment(AppState.self) private var app
    @Environment(\.palette) private var p

    var body: some View {
        if let toast = app.toast {
            HStack(spacing: 14) {
                Text(toast.message)
                if toast.undo != nil {
                    Button("Undo") { app.undoToast() }
                        .buttonStyle(.plain)
                        .fontWeight(.semibold)
                }
            }
            .font(p.body(14))
            .foregroundStyle(p.page)
            .padding(.horizontal, 17)
            .padding(.vertical, 10)
            .background(p.text, in: .rect(cornerRadius: 12))
            .padding(.bottom, 26)
            .transition(.offset(y: 12).combined(with: .opacity))
            .id(toast.id)
        }
    }
}

/// Everything that opens over the window.
private struct Sheets: ViewModifier {
    let defaults: ComposerDefaults

    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var context
    @Environment(\.palette) private var p

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(isPresented: $app.showQuickAdd) {
                QuickAddSheet(defaults: defaults) { app.showQuickAdd = false }.background(p.page)
            }
            .sheet(isPresented: $app.showSearch) {
                SearchPalette { app.showSearch = false }.background(p.page)
            }
            .sheet(isPresented: $app.showProjectEditor) {
                ProjectEditor(project: app.editingProject, parent: app.newProjectParent) { saved in
                    app.showProjectEditor = false
                    if let saved, app.editingProject == nil { app.go(.project(saved.persistentModelID)) }
                }
                .background(p.page)
            }
            .sheet(isPresented: $app.showTemplates) {
                TemplateGallery { created in
                    app.showTemplates = false
                    if let created { app.go(.project(created.persistentModelID)) }
                }
            }
            .confirmationDialog(
                "Delete “\(app.projectToDelete?.name ?? "")” and all its tasks?",
                isPresented: Binding(get: { app.projectToDelete != nil }, set: { if !$0 { app.projectToDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete project", role: .destructive) { deleteProject() }
            } message: {
                Text("This can’t be undone. Archive it instead to keep everything.")
            }
    }

    private func deleteProject() {
        guard let project = app.projectToDelete else { return }
        app.projectToDelete = nil
        app.go(.today)
        withAnimation(.tidal) { context.delete(project) }
        try? context.save()
    }
}

// MARK: - Keyboard

/// Single-key shortcuts, active whenever you're not typing in a field.
@MainActor
final class KeyMonitor {
    /// One for the whole app, however often the window is closed and reopened.
    static let shared = KeyMonitor()
    private var monitor: Any?
    private var lastG: Date = .distantPast

    func install(app: AppState, context: ModelContext) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Local monitors always run on the main thread.
            nonisolated(unsafe) let event = event
            let used = MainActor.assumeIsolated { self?.handle(event, app: app, context: context) ?? false }
            return used ? nil : event
        }
    }

    /// Returns true when the key was used.
    private func handle(_ event: NSEvent, app: AppState, context: ModelContext) -> Bool {
        if app.showQuickAdd || app.showSearch || app.showProjectEditor || app.showTemplates || app.projectToDelete != nil { return false }
        guard NSApp.keyWindow?.attachedSheet == nil, NSApp.keyWindow?.identifier?.rawValue.contains("main") == true else { return false }
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return false }

        // Esc closes the open task, even from inside one of its fields.
        if event.keyCode == 53, app.detailTaskID != nil {
            NSApp.keyWindow?.makeFirstResponder(nil)
            app.closeTask()
            return true
        }
        if NSApp.keyWindow?.firstResponder is NSText { return false }

        switch event.keyCode {
        case 125: return walk(1, app)
        case 126: return walk(-1, app)
        case 53:
            guard app.selectedTaskID != nil else { return false }
            app.selectedTaskID = nil
            return true
        default: break
        }

        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if Date.now.timeIntervalSince(lastG) < 1.2 {
            lastG = .distantPast
            let places: [String: Destination] = ["t": .today, "u": .upcoming, "i": .inbox, "c": .completed]
            if let place = places[key] {
                app.go(place)
                return true
            }
        }
        switch key {
        case "g": lastG = .now; return true
        case "q", "n": app.startAdding(); return true
        case "/": app.showSearch = true; return true
        default: break
        }

        guard let id = app.selectedTaskID ?? app.hoveredTaskID,
              let task = context.model(for: id) as? TaskItem, !task.isDeleted, app.isVisible(task) else { return false }
        return act(on: task, key: key, code: event.keyCode, app: app, context: context)
    }

    private func walk(_ step: Int, _ app: AppState) -> Bool {
        let ids = app.visibleTaskIDs
        guard !ids.isEmpty else { return false }
        if let current = app.selectedTaskID, let i = ids.firstIndex(of: current) {
            app.selectedTaskID = ids[min(max(i + step, 0), ids.count - 1)]
        } else {
            app.selectedTaskID = step > 0 ? ids.first : ids.last
        }
        return true
    }

    private func act(on task: TaskItem, key: String, code: UInt16, app: AppState, context: ModelContext) -> Bool {
        switch key {
        case "1", "2", "3", "4": withAnimation(.tidal) { task.priority = Int(key) ?? 4 }
        case "t": TaskOps.schedule(task, QuickDates.today)
        case "m": TaskOps.schedule(task, QuickDates.tomorrow)
        case "e", "\r": app.open(task)
        case " ": app.toggle(task, in: context)
        default:
            guard code == 51 || code == 117 else { return false }
            app.delete(task, in: context)
        }
        return true
    }
}
