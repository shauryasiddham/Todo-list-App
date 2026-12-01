import AppKit
import SwiftData
import SwiftUI

@main
struct TidalApp: App {
    @State private var app = AppState()
    @State private var updater = Updater()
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
                .onAppear {
                    NSApp.activate()
                    updater.prepareToQuit = { [container] in try? container.mainContext.save() }
                    updater.startAutomaticChecks()
                }
        }
        .modelContainer(container)
        .defaultSize(width: 980, height: 640)
        .windowToolbarStyle(.unified)
        .commands { TidalCommands(app: app, updater: updater, container: container) }

        Settings {
            SettingsView()
                .environment(app)
                .environment(updater)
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
            Button("New To-Do") { app.quickAddFocusTick += 1 }
                .keyboardShortcut("n")
            Button("New Group…") { app.showNewGroup = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }

        CommandGroup(after: .sidebar) {
            Button(app.showInspector ? "Hide Inspector" : "Show Inspector") {
                withAnimation(.tidal) { app.showInspector.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
        }

        CommandMenu("Go") {
            ForEach(SmartList.allCases) { list in
                Button(list.title) { app.selection = .smart(list) }
                    .keyboardShortcut(list.shortcut)
            }
        }

        CommandMenu("Developer") {
            Button("Add 1,000 Sample Tasks") { SampleData.seed(count: 1000, in: container.mainContext) }
            Button("Remove Sample Tasks") { SampleData.removeSamples(in: container.mainContext) }
        }
    }
}
