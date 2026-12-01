import Combine
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(Updater.self) private var updater
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @AppStorage(Prefs.accent) private var accent: AccentChoice = .system

    /// Start of the current day. Only changes at midnight, so lists don't re-query on a timer.
    @State private var today = Calendar.current.startOfDay(for: .now)

    var body: some View {
        @Bindable var app = app

        NavigationSplitView {
            SidebarView(selection: $app.selection, today: today)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 320)
        } detail: {
            Group {
                if let selection = app.selection {
                    TaskListView(selection: selection, today: today)
                        // A fresh view per list keeps each list's query small and its state separate.
                        .id(selection)
                } else {
                    ContentUnavailableView("Pick a list", systemImage: "sidebar.left")
                }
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
        }
        .tint(accent.color)
        .onAppear {
            // Hook SwiftData up to the window's undo manager so ⌘Z / ⇧⌘Z just work.
            context.undoManager = undoManager
        }
        .onChange(of: app.selection) {
            app.flushPending(in: context)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = Calendar.current.startOfDay(for: .now)
        }
    }
}
