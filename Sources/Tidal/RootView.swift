import AppKit
import Combine
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(ThemeStore.self) private var themes
    @Environment(LayoutStore.self) private var layouts
    @Environment(Updater.self) private var updater
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @AppStorage(Prefs.startPage) private var startPage = "today"

    @State private var today = Calendar.current.startOfDay(for: .now)
    @State private var keys = KeyMonitor()
    @State private var didSetStartPage = false

    var body: some View {
        @Bindable var app = app
        let theme = effectiveTheme
        let layout = layouts.prefs

        NavigationSplitView {
            SidebarView(today: today)
                .navigationSplitViewColumnWidth(CGFloat(layouts.prefs.sidebarWidth))
        } detail: {
            ZStack {
                // Keyed by theme so switching projects cross-fades backgrounds.
                ThemedBackground()
                    .id(theme.id)
                    .transition(.opacity)
                destinationView
                    .id(app.destination)
                    .transition(.opacity)
            }
            .overlay(alignment: .top) {
                if updater.bannerVisible {
                    UpdateBanner()
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.tidal, value: updater.bannerVisible)
            .animation(.easeOut(duration: 0.15), value: app.destination)
            .toolbar(removing: .title)
        }
        .background {
            ThemedBackground()
                .id(theme.id)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.6), value: theme)
        .onChange(of: theme, initial: true) { _, new in Motion.apply(new) }
        .tracking(CGFloat(theme.letterSpacing))
        .lineSpacing(CGFloat(theme.lineSpacing))
        .environment(\.theme, theme)
        .environment(\.layout, layout)
        .preferredColorScheme(theme.appearance.colorScheme)
        .tint(theme.accentColor)
        .fontDesign(theme.font.design)
        .overlay {
            if app.showGoalCelebration {
                GoalCelebration(accent: theme.accentColor) { app.showGoalCelebration = false }
            }
        }
        .sheet(isPresented: detailPresented) {
            if let task = detailTask {
                TaskDetailSheet(task: task) { app.detailTaskID = nil }
                    .environment(\.theme, theme)
                    .environment(\.layout, layout)
                    .environment(app)
            }
        }
        .sheet(isPresented: $app.showQuickAdd) {
            QuickAddSheet(defaults: composerDefaults) { app.showQuickAdd = false }
                .environment(\.theme, theme)
                .environment(\.layout, layout)
                .environment(app)
        }
        .sheet(isPresented: $app.showSearch) {
            SearchPalette { app.showSearch = false }
                .environment(\.theme, theme)
                .environment(\.layout, layout)
                .environment(app)
        }
        .sheet(isPresented: $app.showProjectEditor) {
            ProjectEditor(project: app.editingProject, parent: app.newProjectParent) { saved in
                app.showProjectEditor = false
                if let saved, app.editingProject == nil { app.destination = .project(saved.persistentModelID) }
            }
            .environment(\.theme, theme)
            .environment(\.layout, layout)
        }
        .sheet(isPresented: $app.showTemplates) {
            TemplateGallery { created in
                app.showTemplates = false
                if let created { app.destination = .project(created.persistentModelID) }
            }
            .environment(\.theme, theme)
            .environment(\.layout, layout)
        }
        .onAppear {
            context.undoManager = undoManager
            keys.install(app: app, context: context)
            if !didSetStartPage {
                didSetStartPage = true
                switch startPage {
                case "inbox": app.destination = .inbox
                case "upcoming": app.destination = .upcoming
                default: app.destination = .today
                }
            }
        }
        .onChange(of: app.destination) { app.flushPending(in: context) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = Calendar.current.startOfDay(for: .now)
        }
    }

    @ViewBuilder
    private var destinationView: some View {
        switch app.destination {
        case .inbox:
            if let inbox = TidalStore.inbox(in: context) { ProjectScreen(project: inbox) }
        case .today:
            TodayScreen(today: today)
        case .upcoming:
            UpcomingScreen(today: today)
        case .completed:
            CompletedScreen()
        case .project(let id):
            if let project = context.model(for: id) as? Project, !project.isDeleted {
                ProjectScreen(project: project)
            } else {
                EmptyListView(title: "Project not found", message: "It may have been deleted.", symbol: "questionmark.folder")
            }
        }
    }

    /// The project on screen (Inbox included), if any.
    private var currentProject: Project? {
        switch app.destination {
        case .inbox: return TidalStore.inbox(in: context)
        case .project(let id):
            guard let p = context.model(for: id) as? Project, !p.isDeleted else { return nil }
            return p
        default: return nil
        }
    }

    /// The app theme, or the open project's own theme.
    private var effectiveTheme: Theme { themes.theme(for: currentProject) }

    private var detailTask: TaskItem? {
        guard let id = app.detailTaskID, let task = context.model(for: id) as? TaskItem, !task.isDeleted else { return nil }
        return task
    }

    private var detailPresented: Binding<Bool> {
        Binding(get: { app.detailTaskID != nil }, set: { if !$0 { app.detailTaskID = nil } })
    }

    /// Quick add files into whatever you're looking at.
    private var composerDefaults: ComposerDefaults {
        switch app.destination {
        case .today: ComposerDefaults(dueDate: today)
        case .project(let id): ComposerDefaults(project: context.model(for: id) as? Project)
        default: ComposerDefaults()
        }
    }
}

/// Todoist-style single-key shortcuts, active whenever you're not typing in a field.
@MainActor
final class KeyMonitor {
    private var monitor: Any?
    private var lastG: Date = .distantPast

    func install(app: AppState, context: ModelContext) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handle(event, app: app, context: context) ?? event
            }
        }
    }

    private func handle(_ event: NSEvent, app: AppState, context: ModelContext) -> NSEvent? {
        // Leave typing, modified keys and open sheets alone.
        if NSApp.keyWindow?.firstResponder is NSText { return event }
        if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return event }
        if app.showQuickAdd || app.showSearch || app.showProjectEditor || app.showTemplates || app.detailTaskID != nil { return event }

        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // "g" then t / u / i / c
        if Date.now.timeIntervalSince(lastG) < 1.2 {
            lastG = .distantPast
            switch key {
            case "t": app.destination = .today; return nil
            case "u": app.destination = .upcoming; return nil
            case "i": app.destination = .inbox; return nil
            case "c": app.destination = .completed; return nil
            default: break
            }
        }
        if key == "g" { lastG = .now; return nil }
        if key == "q" { app.showQuickAdd = true; return nil }
        if key == "/" { app.showSearch = true; return nil }

        guard let id = app.hoveredTaskID, let task = context.model(for: id) as? TaskItem, !task.isDeleted else {
            return event
        }
        switch key {
        case "1", "2", "3", "4":
            withAnimation(.tidal) { task.priority = Int(key) ?? 4 }
        case "t":
            TaskOps.schedule(task, QuickDates.today)
        case "m":
            TaskOps.schedule(task, QuickDates.tomorrow)
        case "e":
            app.detailTaskID = id
        case " ":
            app.toggle(task, in: context)
        default:
            // ⌫ / ⌦
            if event.keyCode == 51 || event.keyCode == 117 {
                app.hoveredTaskID = nil
                withAnimation(.tidal) { context.delete(task) }
                return nil
            }
            return event
        }
        return nil
    }
}
