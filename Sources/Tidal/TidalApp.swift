import AppKit
import SwiftData
import SwiftUI

@main
struct TidalApp: App {
    @State private var app = AppState()
    @State private var updater = Updater()
    @State private var themes = ThemeStore()
    @State private var layouts = LayoutStore()
    @State private var importer: TaskImporter?
    private let container = TidalStore.makeContainer()

    init() {
        // Lets `swift run` (outside an .app bundle) behave like a normal Dock app.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Tidal", id: "main") {
            RootView()
                .environment(app)
                .environment(updater)
                .environment(themes)
                .environment(layouts)
                .frame(minWidth: 820, minHeight: 520)
                .onAppear {
                    NSApp.activate()
                    updater.prepareToQuit = { [container] in try? container.mainContext.save() }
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
        .windowToolbarStyle(.unifiedCompact)
        .commands { TidalCommands(app: app, updater: updater, container: container) }

        Settings {
            SettingsView()
                .environment(app)
                .environment(updater)
                .environment(themes)
                .environment(layouts)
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

        CommandGroup(replacing: .newItem) {
            Button("Quick Add Task") { app.showQuickAdd = true }
                .keyboardShortcut("n")
            Button("Add Task Here") { app.inlineComposerTick += 1 }
                .keyboardShortcut("n", modifiers: [.command, .option])
            Button("New Project…") { app.openProjectEditor() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Project from Template…") { app.showTemplates = true }
                .keyboardShortcut("t", modifiers: [.command, .shift])
        }

        CommandMenu("Go") {
            Button("Search…") { app.showSearch = true }
                .keyboardShortcut("k")
            Divider()
            Button("Inbox") { app.destination = .inbox }.keyboardShortcut("1")
            Button("Today") { app.destination = .today }.keyboardShortcut("2")
            Button("Upcoming") { app.destination = .upcoming }.keyboardShortcut("3")
            Button("Completed") { app.destination = .completed }.keyboardShortcut("4")
            Divider()
            Button("Productivity") { app.showProductivity.toggle() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
        }

        CommandGroup(after: .toolbar) {
            Button("Toggle List / Board") { toggleBoard() }
                .keyboardShortcut("b", modifiers: [.command, .shift])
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
