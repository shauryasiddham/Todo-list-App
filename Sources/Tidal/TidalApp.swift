import AppKit
import SwiftData
import SwiftUI

@main
@MainActor
enum Launcher {
    static func main() {
        if StoreCheck.isRequested { StoreCheck.run() }
        TidalApp.main()
    }
}

struct TidalApp: App {
    @State private var app: AppState
    @State private var updater = Updater()
    @State private var themes = ThemeStore()
    @State private var layouts = LayoutStore()
    @State private var designs = DesignStore()
    @State private var folds = FoldStore()
    @State private var importer: TaskImporter?
    private let container: ModelContainer

    init() {
        // Lets `swift run` (outside an .app bundle) behave like a normal Dock app.
        NSApplication.shared.setActivationPolicy(.regular)
        let state = AppState(), store = TidalStore.makeContainer()
        _app = State(initialValue: state)
        container = store
        // Before launch finishes, so clicking a reminder while Tidal is closed still opens its task.
        ReminderScheduler.shared.start(container: store, app: state)
    }

    var body: some Scene {
        WindowGroup("Tidal", id: "main") {
            RootView()
                .environment(app)
                .environment(updater)
                .environment(themes)
                .environment(layouts)
                .environment(designs)
                .environment(folds)
                .frame(minWidth: 760, minHeight: 520)
                .onAppear {
                    NSApp.activate()
                    if Snapshot.isRequested {
                        Snapshot.start(app: app, themes: themes, layouts: layouts, designs: designs, folds: folds, updater: updater, container: container)
                        return
                    }
                    updater.prepareToQuit = { [container, app] in
                        app.flushPending(in: container.mainContext)
                        app.removeHidden(in: container.mainContext)
                        try? container.mainContext.save()
                    }
                    updater.startAutomaticChecks()
                    if importer == nil {
                        let started = TaskImporter(container: container)
                        started.start()
                        importer = started
                    }
                }
        }
        .modelContainer(container)
        .defaultSize(width: 1120, height: 720)
        .windowStyle(.hiddenTitleBar)
        .commands { TidalCommands(app: app, updater: updater, container: container) }

        Settings {
            SettingsView()
                .environment(app)
                .environment(updater)
                .environment(themes)
                .environment(layouts)
                .environment(designs)
        }
        .modelContainer(container)
    }
}

struct TidalCommands: Commands {
    let app: AppState
    let updater: Updater
    let container: ModelContainer

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") {
                Task { await updater.check(userInitiated: true) }
            }
        }

        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { app.go(.settings) }
                .keyboardShortcut(",")
        }

        CommandGroup(replacing: .newItem) {
            Button("New Task") { app.startAdding() }
                .keyboardShortcut("n")
            Button("New Project…") { app.openProjectEditor() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Project from Template…") { app.showTemplates = true }
                .keyboardShortcut("t", modifiers: [.command, .shift])
        }

        CommandMenu("Go") {
            Button("Search…") { app.showSearch = true }
                .keyboardShortcut("k")
            Divider()
            Button("Today") { app.go(.today) }.keyboardShortcut("1")
            Button("Upcoming") { app.go(.upcoming) }.keyboardShortcut("2")
            Button("Inbox") { app.go(.inbox) }.keyboardShortcut("3")
            Button("Completed") { app.go(.completed) }.keyboardShortcut("4")
            Divider()
            Button("Progress") { app.go(.progress) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }

        CommandGroup(after: .toolbar) {
            Button("Toggle List / Board") { toggleBoard() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
            Button(app.showSidebar ? "Hide Sidebar" : "Show Sidebar") {
                withAnimation(.tidal) { app.showSidebar.toggle() }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
        }

        CommandMenu("Developer") {
            Button("Import Tasks Now") { TaskImporter(container: container).importPending() }
            Button("Show Import Folder") { TaskImporter.revealFolder() }
            Divider()
            Button("Add Sample Data") { SampleData.seed(in: container.mainContext) }
            Button("Add 1,000 Stress-Test Tasks") { SampleData.stress(count: 1000, in: container.mainContext) }
            Button("Remove Sample Data") { SampleData.remove(in: container.mainContext) }
        }
    }

    @MainActor
    private func toggleBoard() {
        let context = container.mainContext
        let project: Project?
        switch app.destination {
        case .inbox: project = TidalStore.inbox(in: context)
        case .project(let id): project = context.model(for: id) as? Project
        default: project = nil
        }
        guard let project else { return }
        withAnimation(.tidal) { project.viewMode = project.viewMode == .list ? .board : .list }
    }
}
