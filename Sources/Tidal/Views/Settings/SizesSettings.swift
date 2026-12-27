import SwiftUI

/// Settings → Sizes: every dimension in the app, adjusted live.
struct SizesSettings: View {
    @Environment(LayoutStore.self) private var store
    @Environment(ThemeStore.self) private var themes

    /// The looks and custom themes each keep their own sizes.
    private var sizes: LayoutPrefs {
        get { themes.look == nil ? store.prefs : store.lookPrefs }
        nonmutating set { if themes.look == nil { store.prefs = newValue } else { store.lookPrefs = newValue } }
    }
    private var original: LayoutPrefs { themes.look == nil ? LayoutPrefs() : Look.layout }

    private func bind(_ keyPath: WritableKeyPath<LayoutPrefs, Double>) -> Binding<Double> {
        Binding(
            get: { sizes[keyPath: keyPath] },
            set: { sizes[keyPath: keyPath] = $0 }
        )
    }

    var body: some View {
        let layout = sizes

        VStack(spacing: 0) {
        DesignPreview().padding([.horizontal, .top], 20)
        Form {
            Section {
                SizeSlider("Width", value: bind(\.sidebarWidth), range: 200...460, unit: "pt")
                SizeSlider("Row spacing", value: bind(\.sidebarRowPadding), range: 2...14)
                SizeSlider("Icon size", value: bind(\.sidebarIconSize), range: 10...22)
                SizeSlider("Text size", value: bind(\.sidebarTextSize), range: 11...18)
            } header: {
                header("Sidebar") { sizes.resetSidebar(to: original) }
            }

            Section {
                SizeSlider("Content width", value: bind(\.listWidth), range: 560...1400, step: 10, unit: "pt")
                SizeSlider("Row spacing", value: bind(\.rowSpacing), range: 2...20)
                SizeSlider("Checkbox", value: bind(\.checkboxSize), range: 14...28)
                SizeSlider("Task title", value: bind(\.titleSize), range: 11...22)
                SizeSlider("Details & dates", value: bind(\.metaSize), range: 9...16)
            } header: {
                header("Task list") { sizes.resetList(to: original) }
            }

            Section {
                SizeSlider("Column width", value: bind(\.columnWidth), range: 200...460, unit: "pt")
                SizeSlider("Card padding", value: bind(\.cardPadding), range: 4...24)
                SizeSlider("Card spacing", value: bind(\.cardSpacing), range: 2...24)
            } header: {
                header("Board") { sizes.resetBoard(to: original) }
            }

            Section {
                SizeSlider("Page title", value: bind(\.headerSize), range: 16...44)
                SizeSlider("Task window width", value: bind(\.detailWidth), range: 480...1200, step: 10, unit: "pt")
                SizeSlider("Task window height", value: bind(\.detailHeight), range: 420...900, step: 10, unit: "pt")
                SizeSlider("Card corners", value: bind(\.cardRadius), range: 0...28)
                SizeSlider("Panel corners", value: bind(\.panelRadius), range: 0...32)
            } header: {
                header("Other") { sizes.resetOther(to: original) }
            }

            Section {
                Button("Reset all sizes") { withAnimation(.tidal) { sizes = original } }
            }
        }
        .formStyle(.grouped)
        .animation(.tidal, value: layout)
        }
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
