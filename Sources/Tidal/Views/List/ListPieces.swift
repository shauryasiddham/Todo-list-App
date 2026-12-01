import SwiftData
import SwiftUI

/// Big title at the top of every screen, with optional trailing controls.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    var symbol: String?
    var tint: Color = .secondary
    @ViewBuilder var trailing: () -> Trailing

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let symbol {
                Image(systemName: symbol)
                    .font(theme.sized(layout.headerSize * 0.85, .semibold))
                    .foregroundStyle(tint)
            }
            Text(title)
                .font(theme.sized(layout.headerSize, .bold))
                .lineLimit(1)
            if let subtitle {
                Text(subtitle)
                    .font(theme.metaFont)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.top, 18)
        .padding(.bottom, 8)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, symbol: String? = nil, tint: Color = .secondary) {
        self.init(title: title, subtitle: subtitle, symbol: symbol, tint: tint) { EmptyView() }
    }
}

/// "＋ Add task" that turns into a full composer when clicked.
struct InlineAddTask: View {
    let defaults: ComposerDefaults
    var listenToShortcut = false

    @Environment(AppState.self) private var app
    @Environment(\.theme) private var theme
    @State private var open = false
    @State private var hovering = false
    @State private var focusTick = 0

    var body: some View {
        Group {
            if open {
                TaskComposer(defaults: defaults, focusTick: focusTick) {
                    withAnimation(.tidal) { open = false }
                }
                .padding(.vertical, 6)
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            } else {
                Button {
                    withAnimation(.tidal) { open = true }
                    focusTick += 1
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(hovering ? Color.white : theme.accentColor)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(hovering ? theme.accentColor : .clear))
                        Text("Add task")
                            .font(theme.bodyFont)
                            .foregroundStyle(hovering ? theme.accentColor : .secondary)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .onChange(of: app.inlineComposerTick) {
            guard listenToShortcut else { return }
            withAnimation(.tidal) { open = true }
            focusTick += 1
        }
    }
}

/// Collapsible section header with a menu, and a drop target for moving tasks in.
struct SectionHeaderView: View {
    let section: TaskSection
    let count: Int

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var renaming = false
    @State private var name = ""
    @State private var targeted = false

    var body: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(.tidal) { section.isCollapsed.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .rotationEffect(.degrees(section.isCollapsed ? 0 : 90))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)

            if renaming {
                TextField("Section name", text: $name)
                    .textFieldStyle(.plain)
                    .font(theme.headlineFont)
                    .onSubmit(commitRename)
                    .onExitCommand { renaming = false }
            } else {
                Text(section.name)
                    .font(theme.headlineFont)
                    .onTapGesture(count: 2) { startRename() }
            }
            Text("\(count)")
                .font(theme.metaFont)
                .foregroundStyle(.tertiary)
            Spacer()
            Menu {
                Button("Rename Section") { startRename() }
                Button("Delete Section", role: .destructive) {
                    withAnimation(.tidal) { context.delete(section) }
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 24, height: 20)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(.top, 18)
        .padding(.bottom, 6)
        .padding(.horizontal, 4)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1)
        }
        .background {
            RoundedRectangle(cornerRadius: 6).fill(theme.accentColor.opacity(targeted ? 0.12 : 0))
        }
        .dropDestination(for: String.self) { ids, _ in
            return TaskOps.move(ids, to: section.project, section: section, in: context)
        } isTargeted: { targeted = $0 }
    }

    private func startRename() {
        name = section.name
        renaming = true
    }

    private func commitRename() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { section.name = trimmed }
        renaming = false
    }
}

/// "Add section" divider, as in Todoist.
struct AddSectionDivider: View {
    let project: Project

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @State private var hovering = false
    @State private var adding = false
    @State private var name = ""

    var body: some View {
        Group {
            if adding {
                HStack {
                    TextField("Name this section", text: $name)
                        .textFieldStyle(.plain)
                        .font(theme.headlineFont)
                        .onSubmit(add)
                        .onExitCommand { adding = false }
                    Button("Cancel") { adding = false }.buttonStyle(.glass).controlSize(.small)
                    Button("Add section", action: add).buttonStyle(.glassProminent).controlSize(.small).tint(theme.accentColor)
                }
                .padding(10)
                .themedSurface(theme)
            } else {
                Button {
                    name = ""
                    withAnimation(.tidal) { adding = true }
                } label: {
                    HStack(spacing: 8) {
                        Rectangle().fill(theme.accentColor).frame(height: 1)
                        Text("Add section").font(theme.metaFont.weight(.semibold)).foregroundStyle(theme.accentColor)
                        Rectangle().fill(theme.accentColor).frame(height: 1)
                    }
                    .padding(.vertical, 10)
                    .opacity(hovering ? 1 : 0)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
            }
        }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }

    private func add() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        withAnimation(.tidal) { context.insert(TaskSection(name: trimmed, project: project)) }
        adding = false
    }
}

/// Lays a screen out at a comfortable reading width, Todoist style.
struct ScreenScroll<Content: View>: View {
    @ViewBuilder var content: () -> Content

    @Environment(\.layout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: CGFloat(layout.listWidth), alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.bottom, 80)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }
}

struct EmptyListView: View {
    let title: String
    let message: String
    let symbol: String

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(theme.accentColor.gradient)
                .symbolRenderingMode(.hierarchical)
            Text(title).font(theme.headlineFont)
            Text(message)
                .font(theme.metaFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }
}
