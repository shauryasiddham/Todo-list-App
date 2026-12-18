import SwiftData
import SwiftUI

/// Browse the template library, preview one, and create a project from it.
struct TemplateGallery: View {
    let onDone: (Project?) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    @State private var category: ProjectTemplate.Category?
    @State private var search = ""
    @State private var selected: ProjectTemplate?
    @State private var name = ""
    @State private var color: ProjectColor = .blue

    private var filtered: [ProjectTemplate] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return TemplateLibrary.all.filter { template in
            let inCategory = category == nil || template.category == category
            let matches = q.isEmpty || template.name.lowercased().contains(q) || template.summary.lowercased().contains(q)
            return inCategory && matches
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider().opacity(0.5)
            grid
            Divider().opacity(0.5)
            preview
        }
        .frame(width: 980, height: 620)
        .background(ThemedBackground().opacity(0.4))
        .onAppear {
            if selected == nil, let first = TemplateLibrary.all.first { select(first) }
        }
    }

    // MARK: Categories

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Templates").font(theme.sized(18, .bold)).padding(.bottom, 8)
            TextField("Search", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(.bottom, 8)
            categoryButton(nil, title: "All", symbol: "square.grid.2x2.fill")
            ForEach(ProjectTemplate.Category.allCases) { c in
                categoryButton(c, title: c.rawValue, symbol: c.symbol)
            }
            Spacer()
            Button("Close") { onDone(nil) }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.glass)
        }
        .padding(16)
        .frame(width: 190)
    }

    private func categoryButton(_ c: ProjectTemplate.Category?, title: String, symbol: String) -> some View {
        let isOn = category == c
        return Button {
            withAnimation(.tidal) { category = c }
        } label: {
            Label(title, systemImage: symbol)
                .font(theme.sized(13, isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? theme.accentColor : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(theme.accentColor.opacity(isOn ? 0.14 : 0)))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: Grid

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                ForEach(filtered) { template in
                    TemplateCard(template: template, selected: selected?.id == template.id)
                        .onTapGesture { withAnimation(.tidal) { select(template) } }
                        .onTapGesture(count: 2) { select(template); use() }
                }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Preview

    @ViewBuilder
    private var preview: some View {
        if let template = selected {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: template.symbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(color.color.gradient, in: .rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).font(theme.headlineFont)
                        Text("\(template.taskCount) tasks · \(template.viewMode.title) view")
                            .font(theme.smallFont).foregroundStyle(.secondary)
                    }
                }
                Text(template.summary).font(theme.metaFont).foregroundStyle(.secondary)

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(template.looseTasks, id: \.self) { previewTask($0) }
                        ForEach(template.sections, id: \.self) { section in
                            Text(section.name).font(theme.smallFont.weight(.bold)).padding(.top, 6)
                            ForEach(section.tasks, id: \.self) { previewTask($0) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider().opacity(0.5)
                TextField("Project name", text: $name).textFieldStyle(.roundedBorder)
                HStack(spacing: 5) {
                    ForEach(ProjectColor.allCases.prefix(12)) { c in
                        Circle()
                            .fill(c.color)
                            .frame(width: 15, height: 15)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(color == c ? 0.9 : 0), lineWidth: 1.5).padding(-2.5))
                            .onTapGesture { withAnimation(.tidalPop) { color = c } }
                    }
                }
                Button(action: use) {
                    Label("Use template", systemImage: "plus.square.on.square").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(color.color)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
            .frame(width: 300)
        } else {
            Color.clear.frame(width: 300)
        }
    }

    private func previewTask(_ task: TemplateTask) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .strokeBorder(Priority.color(task.priority), lineWidth: 1.4)
                .frame(width: 12, height: 12)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).font(theme.metaFont)
                if let every = task.recurrence {
                    Label(every, systemImage: "arrow.triangle.2.circlepath")
                        .font(theme.smallFont).foregroundStyle(theme.accentColor)
                }
                if !task.subtasks.isEmpty {
                    Text("\(task.subtasks.count) sub-tasks").font(theme.smallFont).foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func select(_ template: ProjectTemplate) {
        selected = template
        name = template.name.components(separatedBy: ":").first ?? template.name
        color = template.color
    }

    private func use() {
        guard let template = selected else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let project = TemplateFactory.instantiate(template, name: trimmed, color: color, in: context)
        onDone(project)
    }
}

struct TemplateCard: View {
    let template: ProjectTemplate
    let selected: Bool

    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: CGFloat(layout.cardRadius), style: .continuous)
                    .fill(LinearGradient(colors: [template.color.color, template.color.color.opacity(0.55)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: template.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .padding(12)
            }
            .frame(height: 84)
            Text(template.name).font(theme.sized(13, .semibold)).lineLimit(2)
            Text("\(template.category.rawValue) · \(template.taskCount) tasks")
                .font(theme.smallFont).foregroundStyle(.secondary)
        }
        .padding(10)
        .themedSurface(theme, radius: CGFloat(layout.cardRadius) + 4, role: .card)
        .overlay {
            RoundedRectangle(cornerRadius: CGFloat(layout.cardRadius) + 4, style: .continuous)
                .strokeBorder(theme.accentColor, lineWidth: selected ? 2 : 0)
        }
        .scaleEffect(hovering ? 1.02 : 1)
        .animation(.tidal, value: hovering)
        .onHover { hovering = $0 }
        .contentShape(.rect)
    }
}
