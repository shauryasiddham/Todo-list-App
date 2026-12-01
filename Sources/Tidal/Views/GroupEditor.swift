import SwiftData
import SwiftUI

/// Create or edit a group: name, colour and symbol.
struct GroupEditor: View {
    let group: TodoGroup?
    var onCreate: ((TodoGroup) -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allGroups: [TodoGroup]

    @State private var name = ""
    @State private var color: GroupColor = .blue
    @State private var symbol = "circle.fill"
    @FocusState private var nameFocused: Bool

    init(group: TodoGroup?, onCreate: ((TodoGroup) -> Void)? = nil) {
        self.group = group
        self.onCreate = onCreate
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(color.color.gradient, in: .rect(cornerRadius: 12, style: .continuous))
                    .contentTransition(.symbolEffect(.replace))
                    .animation(.tidal, value: color)

                TextField("Group name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.title2.weight(.semibold))
                    .focused($nameFocused)
                    .onSubmit(save)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Colour").font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(GroupColor.allCases) { c in
                        Circle()
                            .fill(c.color.gradient)
                            .frame(width: 22, height: 22)
                            .overlay {
                                Circle()
                                    .strokeBorder(.primary.opacity(color == c ? 0.9 : 0), lineWidth: 2)
                                    .padding(-4)
                            }
                            .scaleEffect(color == c ? 1.1 : 1)
                            .contentShape(Circle())
                            .onTapGesture { withAnimation(.tidalPop) { color = c } }
                            .accessibilityLabel(c.rawValue.capitalized)
                    }
                }
                .padding(.vertical, 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Symbol").font(.subheadline).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 6), count: 8), spacing: 6) {
                    ForEach(GroupSymbols.all, id: \.self) { s in
                        Image(systemName: s)
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 32, height: 32)
                            .foregroundStyle(symbol == s ? .white : .primary)
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(symbol == s ? AnyShapeStyle(color.color) : AnyShapeStyle(.quaternary))
                            }
                            .contentShape(.rect)
                            .onTapGesture { withAnimation(.tidalPop) { symbol = s } }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(group == nil ? "Create" : "Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.glassProminent)
                    .disabled(trimmedName.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 380)
        .onAppear {
            if let group {
                name = group.name
                color = group.color
                symbol = group.symbol
            } else {
                color = GroupColor.next(after: allGroups.count)
            }
            nameFocused = true
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        if let group {
            group.name = trimmedName
            group.colorKey = color.rawValue
            group.symbol = symbol
        } else {
            let newGroup = TodoGroup(name: trimmedName, color: color, symbol: symbol)
            withAnimation(.tidal) { context.insert(newGroup) }
            // Save so the group gets its permanent ID before we navigate to it.
            try? context.save()
            onCreate?(newGroup)
        }
        dismiss()
    }
}
