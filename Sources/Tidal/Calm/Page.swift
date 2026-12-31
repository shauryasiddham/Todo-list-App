import SwiftData
import SwiftUI
import TidalCore

/// A centred, comfortably narrow page that scrolls.
struct Page<Content: View>: View {
    var width: Double?
    @ViewBuilder var content: () -> Content

    @Environment(AppState.self) private var app
    @Environment(\.layout) private var layout

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) { content() }
                    .frame(maxWidth: width ?? layout.listWidth, alignment: .leading)
                    .padding(.horizontal, 36)
                    .padding(.top, 74)
                    .padding(.bottom, 110)
                    .frame(maxWidth: .infinity)
            }
            .task(id: app.revealingTaskID) {
                guard let id = app.revealingTaskID else { return }
                try? await Task.sleep(for: .seconds(0.3))
                guard !Task.isCancelled else { return }
                app.finishRevealing(id)
            }
            .onChange(of: app.selectedTaskID) { _, id in
                guard let id else { return }
                withAnimation(.tidal) { proxy.scrollTo(id) }
            }
            .onChange(of: app.detailTaskID) { _, id in
                guard let id, app.visibleTaskIDs.contains(id) else { return }
                Task {
                    // Once the card has grown, bring all of it into view.
                    try? await Task.sleep(for: .seconds(0.3))
                    guard app.detailTaskID == id else { return }
                    withAnimation(.tidal) { proxy.scrollTo(id) }
                }
            }
        }
    }
}

/// The page's own title, at the size set in Advanced.
struct PageTitle: View {
    let text: String
    @Environment(\.layout) private var layout

    init(_ text: String) { self.text = text }

    var body: some View { Heading(text, size: layout.headerSize) }
}

struct EmptyNote: View {
    let title: String
    let message: String

    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Heading(title, size: 21)
            Text(message).font(p.body(13.5)).foregroundStyle(p.quiet)
        }
        .padding(.top, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }
}

/// Highlights whatever it wraps while tasks are dragged over it.
struct TaskDrop: ViewModifier {
    var radius: CGFloat = 8
    let action: ([String]) -> Bool

    @Environment(\.palette) private var p
    @State private var targeted = false

    init(radius: CGFloat = 8, action: @escaping ([String]) -> Bool) {
        self.radius = radius
        self.action = action
    }

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(targeted ? p.strongWash : .clear))
            .dropDestination(for: String.self) { items, _ in
                return action(items)
            } isTargeted: { inside in
                withAnimation(Motion.quick) { targeted = inside }
            }
    }
}

extension View {
    /// Tells the arrow keys which tasks are on this page, in order.
    func walks(_ tasks: [TaskItem], in app: AppState) -> some View {
        let ids = tasks.map(\.persistentModelID)
        return onChange(of: ids, initial: true) { _, new in app.visibleTaskIDs = new }
            .onDisappear { if app.visibleTaskIDs == ids { app.visibleTaskIDs = [] } }
    }
}
