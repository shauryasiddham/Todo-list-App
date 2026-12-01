import SwiftUI

struct SettingsView: View {
    @AppStorage(Prefs.accent) private var accent: AccentChoice = .system
    @AppStorage(Prefs.completionDelay) private var completionDelay = 0.9
    @AppStorage(Prefs.haptics) private var haptics = true
    @AppStorage(Prefs.autoUpdates) private var autoUpdates = true
    @Environment(Updater.self) private var updater

    var body: some View {
        Form {
            Section("Appearance") {
                LabeledContent("Accent colour") {
                    HStack(spacing: 10) {
                        ForEach(AccentChoice.allCases) { choice in
                            VStack(spacing: 4) {
                                ZStack {
                                    if choice == .system {
                                        Circle().fill(
                                            AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                                                            center: .center)
                                        )
                                    } else {
                                        Circle().fill(choice.swatch.gradient)
                                    }
                                }
                                .frame(width: 22, height: 22)
                                .overlay {
                                    Circle()
                                        .strokeBorder(.primary.opacity(accent == choice ? 0.85 : 0), lineWidth: 2)
                                        .padding(-4)
                                }
                                .scaleEffect(accent == choice ? 1.1 : 1)

                                Text(choice.title)
                                    .font(.caption2)
                                    .foregroundStyle(accent == choice ? .primary : .secondary)
                            }
                            .contentShape(.rect)
                            .onTapGesture { withAnimation(.tidalPop) { accent = choice } }
                            .accessibilityAddTraits(accent == choice ? [.isButton, .isSelected] : .isButton)
                            .accessibilityLabel(choice.title)
                        }
                    }
                }
            }

            Section("Completing tasks") {
                LabeledContent("Linger before leaving") {
                    HStack {
                        Slider(value: $completionDelay, in: 0...2.5, step: 0.1)
                            .frame(width: 180)
                        Text(completionDelay == 0 ? "Instant" : String(format: "%.1fs", completionDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                Text("How long a checked task stays visible, so you can click it again to undo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Trackpad haptic when checking", isOn: $haptics)
            }

            Section("Updates") {
                LabeledContent("Version", value: updater.currentVersion.description)
                Toggle("Check for updates automatically", isOn: $autoUpdates)
                    .onChange(of: autoUpdates) { _, on in
                        if on { updater.startAutomaticChecks() } else { updater.stopAutomaticChecks() }
                    }
                HStack {
                    if let last = updater.lastChecked {
                        Text("Last checked \(last.formatted(.relative(presentation: .named)))")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Never checked").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Now") {
                        Task { await updater.check(userInitiated: true) }
                    }
                    .disabled(updater.phase == .checking)
                }
                .font(.callout)
            }

            Section("Quick add") {
                VStack(alignment: .leading, spacing: 6) {
                    syntaxRow("tomorrow 7pm, fri, next week, in 3 days, dec 5", "date & time")
                    syntaxRow("#work", "file into a group (creates it if new)")
                    syntaxRow("!1  !2  !3", "priority: high, medium, low")
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .tint(accent.color)
    }

    private func syntaxRow(_ example: String, _ meaning: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(example)
                .font(.callout.monospaced())
            Spacer()
            Text(meaning)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
