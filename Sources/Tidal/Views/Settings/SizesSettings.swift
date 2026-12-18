import SwiftUI

/// Settings → Sizes: every dimension in the app, adjusted live.
struct SizesSettings: View {
    @Environment(LayoutStore.self) private var store
    @Environment(\.theme) private var theme

    private func bind(_ keyPath: WritableKeyPath<LayoutPrefs, Double>) -> Binding<Double> {
        Binding(
            get: { store.prefs[keyPath: keyPath] },
            set: { store.prefs[keyPath: keyPath] = $0 }
        )
    }

    var body: some View {
        let layout = store.prefs

        Form {
            Section {
                SizePreview()
                    .environment(\.layout, layout)
                    .frame(height: 130)
                    .listRowInsets(EdgeInsets())
            }

            Section {
                SizeSlider("Width", value: bind(\.sidebarWidth), range: 200...460, unit: "pt")
                SizeSlider("Row spacing", value: bind(\.sidebarRowPadding), range: 2...14)
                SizeSlider("Icon size", value: bind(\.sidebarIconSize), range: 10...22)
                SizeSlider("Text size", value: bind(\.sidebarTextSize), range: 11...18)
            } header: {
                header("Sidebar") { store.prefs.resetSidebar() }
            }

            Section {
                SizeSlider("Content width", value: bind(\.listWidth), range: 560...1400, step: 10, unit: "pt")
                SizeSlider("Row spacing", value: bind(\.rowSpacing), range: 2...20)
                SizeSlider("Checkbox", value: bind(\.checkboxSize), range: 14...28)
                SizeSlider("Task title", value: bind(\.titleSize), range: 11...22)
                SizeSlider("Details & dates", value: bind(\.metaSize), range: 9...16)
                SizeSlider("Sub-task indent", value: bind(\.subtaskIndent), range: 12...48)
            } header: {
                header("Task list") { store.prefs.resetList() }
            }

            Section {
                SizeSlider("Column width", value: bind(\.columnWidth), range: 200...460, unit: "pt")
                SizeSlider("Card padding", value: bind(\.cardPadding), range: 4...24)
                SizeSlider("Card spacing", value: bind(\.cardSpacing), range: 2...24)
            } header: {
                header("Board") { store.prefs.resetBoard() }
            }

            Section {
                SizeSlider("Page title", value: bind(\.headerSize), range: 16...44)
                SizeSlider("Task window width", value: bind(\.detailWidth), range: 620...1200, step: 10, unit: "pt")
                SizeSlider("Task window height", value: bind(\.detailHeight), range: 420...900, step: 10, unit: "pt")
                SizeSlider("Card corners", value: bind(\.cardRadius), range: 0...28)
                SizeSlider("Panel corners", value: bind(\.panelRadius), range: 0...32)
                SizeSlider("Chip corners", value: bind(\.chipRadius), range: 0...99)
            } header: {
                header("Other") { store.prefs.resetOther() }
            }

            Section {
                Button("Reset all sizes") { withAnimation(.tidal) { store.prefs = LayoutPrefs() } }
            }
        }
        .formStyle(.grouped)
        .animation(.tidal, value: layout)
    }

    private func header(_ title: String, reset: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button("Reset") { withAnimation(.tidal) { reset() } }
                .buttonStyle(.borderless)
                .font(.caption)
        }
    }
}

struct SizeSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var unit: String = ""

    init(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double = 1, unit: String = "") {
        self.title = title
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: $value, in: range, step: step)
                    .frame(width: 220)
                Text("\(Int(value.rounded()))\(unit)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}

/// A mini sidebar row, task row and board card that react to the sliders.
struct SizePreview: View {
    @Environment(\.theme) private var theme
    @Environment(\.layout) private var layout

    var body: some View {
        ZStack {
            ThemedBackground()
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    previewNavRow("Today", "calendar.circle.fill", .green, selected: true)
                    previewNavRow("Inbox", "tray.fill", .blue, selected: false)
                }
                .frame(width: CGFloat(layout.sidebarWidth) * 0.45)
                .padding(6)
                .themedSurface(theme, radius: CGFloat(layout.panelRadius))

                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 10) {
                        Circle()
                            .strokeBorder(Priority.color(1), lineWidth: 1.8)
                            .frame(width: CGFloat(layout.checkboxSize), height: CGFloat(layout.checkboxSize))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Finish design review").font(theme.sized(layout.titleSize))
                            Text("Today · Work").font(theme.sized(layout.metaSize)).foregroundStyle(.green)
                        }
                    }
                    .padding(.vertical, CGFloat(layout.rowSpacing))
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Board card").font(theme.sized(layout.titleSize))
                    Text("Tomorrow").font(theme.sized(layout.metaSize)).foregroundStyle(.orange)
                }
                .padding(CGFloat(layout.cardPadding))
                .frame(width: CGFloat(layout.columnWidth) * 0.55, alignment: .leading)
                .themedSurface(theme, radius: CGFloat(layout.cardRadius), role: .card)
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func previewNavRow(_ title: String, _ symbol: String, _ tint: Color, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(theme.sized(layout.sidebarIconSize))
                .foregroundStyle(tint)
            Text(title).font(theme.sized(layout.sidebarTextSize))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, CGFloat(layout.sidebarRowPadding))
        .background(RoundedRectangle(cornerRadius: 8).fill(theme.accentColor.opacity(selected ? 0.14 : 0)))
    }
}
