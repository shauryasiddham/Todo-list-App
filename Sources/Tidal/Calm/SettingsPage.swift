import SwiftUI
import TidalCore

/// One short page. Everything older and finer-grained is behind Advanced.
struct SettingsPage: View {
    @Environment(ThemeStore.self) private var themes
    @Environment(Updater.self) private var updater
    @Environment(DesignStore.self) private var designs
    @Environment(AppState.self) private var app
    @Environment(\.palette) private var p
    @Environment(\.openSettings) private var openAdvanced
    @AppStorage(Prefs.openStyle) private var openStyle: OpenStyle = .grow
    @AppStorage(Prefs.reminders) private var reminders = true
    @AppStorage(Prefs.eveningHour) private var evening = 18
    @AppStorage(Prefs.morningHour) private var morning = 9
    @AppStorage(Prefs.dailyGoal) private var goal = 5
    @AppStorage(Prefs.autoUpdates) private var autoUpdates = true

    private var scheduler: ReminderScheduler { .shared }

    var body: some View {
        Page(width: 740) {
            PageTitle("Settings")
            group("Look") { looks }
            group("Appearance") { appearance }
            group("Sections") { starts }
            group("Opening a task") { openStyles }
            group("Your day") {
                reminderSettings
                line("Daily goal", "Tasks a day to keep your streak.") {
                    HStack(spacing: 4) {
                        stepButton("minus", "Lower goal") { goal = max(1, goal - 1) }
                        Text("\(goal)").font(p.body(14, .semibold)).monospacedDigit().frame(minWidth: 26)
                        stepButton("plus", "Raise goal") { goal = min(50, goal + 1) }
                    }
                }
            }
            group("Updates") {
                line("Tidal \(updater.currentVersion.description)", "Check for new versions automatically.") {
                    HStack(spacing: 16) {
                        Button("Check now") { Task { await updater.check(userInitiated: true) } }.buttonStyle(QuietButton())
                        PillSwitch(isOn: $autoUpdates, label: "Check for updates automatically")
                    }
                }
            }
            HStack(spacing: 20) {
                Button("Advanced…") { openAdvanced() }.buttonStyle(QuietButton())
                if themes.look == nil {
                    Text("You’re using a custom theme.").foregroundStyle(p.quiet)
                    Button("Back to Clay") { choose(.clay) }.buttonStyle(QuietButton())
                }
            }
            .padding(.top, 36)
        }
        .font(p.body(14))
        .foregroundStyle(p.text)
        .onChange(of: reminders) { scheduler.refreshSoon() }
        .onChange(of: evening) { scheduler.refreshSoon() }
        .onChange(of: morning) { scheduler.refreshSoon() }
        .onChange(of: autoUpdates) { _, on in
            if on { updater.startAutomaticChecks() } else { updater.stopAutomaticChecks() }
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(p.body(15, .semibold)).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.top, 36)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line<Trailing: View>(_ title: String, _ detail: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(p.body(13)).foregroundStyle(p.quiet)
            }
            Spacer()
            trailing()
        }
        .padding(.vertical, 5)
    }

    private func stepButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 29, height: 29)
                .background(p.wash, in: .rect(cornerRadius: 9))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Looks

    private func choose(_ look: Look) {
        withAnimation(.easeInOut(duration: 0.4)) { themes.look = look }
        themes.applyAppearance()
    }

    private var looks: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Look.allCases) { look in
                Choice(title: look.title, detail: look.summary, selected: themes.look == look) { choose(look) } picture: {
                    LookPicture(palette: look.palette(dark: p.dark))
                }
            }
        }
    }

    private var appearance: some View {
        HStack(spacing: 2) {
            ForEach([Theme.Appearance.light, .dark, .system]) { mode in
                let on = themes.appearance == mode
                Button {
                    withAnimation(.easeInOut(duration: 0.4)) { themes.appearance = mode }
                } label: {
                    Text(mode == .system ? "Auto" : mode.title)
                        .foregroundStyle(on ? p.text : p.quiet)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(on ? p.raised : .clear)
                                .shadow(color: .black.opacity(on ? 0.12 : 0), radius: 2, y: 1)
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(p.wash, in: .rect(cornerRadius: 11))
        .disabled(themes.look == nil)
        .opacity(themes.look == nil ? 0.5 : 1)
    }

    private var starts: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(DesignStart.allCases) { start in
                    Choice(title: start.title, detail: start.summary, selected: designs.start == start) {
                        guard designs.start != start else { return }
                        designs.apply(start.prefs)
                        app.say("Switched to \(start.title).") { designs.undo() }
                    } picture: {
                        StartPicture(palette: base.designed(by: start.prefs))
                    }
                }
            }
            HStack(spacing: 14) {
                if designs.start == nil { Text("You’re using your own design.").foregroundStyle(p.quiet) }
                Button("Adjust highlights, sections, opacity…") { openAdvanced() }.buttonStyle(QuietButton())
            }
        }
    }

    private var base: Palette { themes.palette(for: nil) }

    private var openStyles: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(OpenStyle.allCases) { style in
                Choice(title: style.title, detail: style.summary, selected: openStyle == style) { openStyle = style } picture: {
                    OpenPicture(style: style)
                }
            }
        }
    }

    // MARK: Reminders

    @ViewBuilder
    private var reminderSettings: some View {
        line("Reminders", "Before every deadline, even when Tidal is closed.") {
            PillSwitch(isOn: $reminders, label: "Reminders")
        }
        if reminders {
            VStack(alignment: .leading, spacing: 9) {
                permissionLine
                timing("Evening before") { hourMenu($evening, 15...22, "Evening reminder") }
                timing("On the day") { hourMenu($morning, 5...12, "Morning reminder") }
                timing("Tasks with a time") { Text("1 hour before, then at the time") }
                timing("Priority 1") { Text("Also 3 days before") }
                timing("Missed deadlines") { Text("One nudge the next morning") }
            }
            .font(p.body(13.5))
            .padding(.leading, 18)
            .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private var permissionLine: some View {
        switch scheduler.permission {
        case .denied:
            HStack {
                Text("Notifications are off for Tidal in System Settings.").foregroundStyle(p.tintText)
                Spacer()
                Button("Open System Settings") { scheduler.openSystemSettings() }.buttonStyle(QuietButton())
            }
        case .notAsked:
            HStack {
                Text("macOS will ask before the first one.").foregroundStyle(p.quiet)
                Spacer()
                Button("Allow now") { scheduler.requestPermission() }.buttonStyle(QuietButton())
            }
        case .allowed, .unknown:
            EmptyView()
        }
    }

    private func timing<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack {
            Text(title).foregroundStyle(p.quiet)
            Spacer()
            trailing()
        }
    }

    private func hourMenu(_ hour: Binding<Int>, _ range: ClosedRange<Int>, _ name: String) -> some View {
        QuietMenu(title: Self.clock(hour.wrappedValue), isSet: true, name: name) {
            ForEach(range, id: \.self) { h in Button(Self.clock(h)) { hour.wrappedValue = h } }
        }
        .padding(.vertical, -4)
        .padding(.trailing, -7)
    }

    private static func clock(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return DueFormatter.shared.timeLabel(for: date)
    }
}

/// A picture with a name under it that can be picked.
private struct Choice<Picture: View>: View {
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder var picture: () -> Picture

    @Environment(\.palette) private var p
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                picture()
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(p.edge))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(p.tint, lineWidth: 2).padding(-4).opacity(selected ? 1 : 0))
                    .offset(y: hovering && !selected ? -2 : 0)
                    .padding(.bottom, 9)
                Text(title).font(p.body(14, .semibold))
                Text(detail).font(p.body(13)).foregroundStyle(p.quiet).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.standard, value: hovering)
        .animation(Motion.standard, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct LookPicture: View {
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Heading("Good day", size: 19).padding(.bottom, 5)
            Capsule().fill(palette.tint).frame(width: 46, height: 5)
            Capsule().fill(palette.circle.opacity(0.5)).frame(width: 96, height: 5)
            Capsule().fill(palette.circle.opacity(0.5)).frame(width: 74, height: 5)
        }
        .padding(15)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .background(palette.page)
        .environment(\.palette, palette)
    }
}

struct StartPicture: View {
    let palette: Palette

    var body: some View {
        let p = palette, d = palette.design
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(i == 0 ? p.tint : p.circle.opacity(0.5)).frame(width: i == 0 ? 26 : 20, height: 4)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(p.sidebarFill)
            .overlay(alignment: .trailing) { if d.sidebarDivider { Rectangle().fill(p.edge).frame(width: 1) } }
            VStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(p.cardFill(noticed: false))
                        .overlay(alignment: .leading) {
                            if d.priorityStrip > 0, i < 2 { Rectangle().fill(p.priority(i + 1) ?? .clear).frame(width: d.priorityStrip * 0.6) }
                        }
                        .clipShape(.rect(cornerRadius: 4))
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(p.cardEdge(noticed: false)) }
                }
            }
            .padding(7)
            .background { RoundedRectangle(cornerRadius: 8).fill(p.sectionFill) }
            .overlay { if d.framesSections { RoundedRectangle(cornerRadius: 8).strokeBorder(p.sectionEdge) } }
            .padding(9)
        }
        .frame(height: 104)
        .background(p.page)
    }
}

private struct OpenPicture: View {
    let style: OpenStyle
    @Environment(\.palette) private var p

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 7) {
                bar
                if style == .grow { panel.frame(height: 28) }
                bar
                bar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if style == .beside {
                panel.frame(width: 66).frame(maxWidth: .infinity, alignment: .trailing).padding(-3)
            }
            if style == .popup { panel.frame(width: 100, height: 46) }
        }
        .padding(13)
        .frame(height: 88)
        .background(p.wash)
    }

    private var bar: some View { Capsule().fill(p.circle.opacity(0.5)).frame(width: 110, height: 5) }
    private var panel: some View {
        RoundedRectangle(cornerRadius: 7).fill(p.raised).shadow(color: .black.opacity(0.14), radius: 4, y: 2)
    }
}

struct PillSwitch: View {
    @Binding var isOn: Bool
    let label: String
    @Environment(\.palette) private var p

    var body: some View {
        Toggle(label, isOn: $isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .tint(p.tint)
            .accessibilityLabel(label)
    }
}
