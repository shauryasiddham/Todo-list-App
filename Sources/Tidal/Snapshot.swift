import AppKit
import QuartzCore
import SwiftData
import SwiftUI
import TidalCore

/// `Tidal --snapshots <folder>`: opens the real window with made-up tasks held in memory,
/// photographs each screen, and quits. Lets the design be checked on a build machine.
@MainActor
enum Snapshot {
    nonisolated static let isRequested = CommandLine.arguments.contains("--snapshots")

    /// Where marked views are on screen, so the checks can see and click them.
    fileprivate(set) static var marks: [String: (owner: UUID, frame: CGRect)] = [:]

    private static var folder: URL {
        let i = CommandLine.arguments.firstIndex(of: "--snapshots") ?? 0
        let path = CommandLine.arguments.indices.contains(i + 1) ? CommandLine.arguments[i + 1] : "snapshots"
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private static var started = false

    static func start(app: AppState, themes: ThemeStore, layouts: LayoutStore, designs: DesignStore,
                      folds: FoldStore, updater: Updater, container: ModelContainer) {
        guard !started else { return }
        started = true
        Task {
            if CommandLine.arguments.contains("--scroll-only") {
                await compareScrolling(app: app, themes: themes, designs: designs, context: container.mainContext)
                exit(0)
            }
            checkReadability()
            await run(app: app, themes: themes, designs: designs, folds: folds, container: container) {
                AnyView(SettingsView()
                    .environment(app).environment(themes).environment(layouts).environment(designs).environment(updater)
                    .modelContainer(container))
            }
            exit(0)
        }
    }

    /// Every look, at both ends of every strength: text must stay readable.
    private static func checkReadability() {
        var worst = 21.0, count = 0
        for look in Look.allCases {
            for dark in [false, true] {
                for mask in 0..<64 {
                    func pick(_ bit: Int) -> Double { mask & (1 << bit) == 0 ? 0 : 1 }
                    var d = DesignPrefs()
                    (d.sectionFill, d.sidebarFill, d.cardOpacity) = (pick(0), pick(0), pick(1))
                    (d.hoverStrength, d.selectedStrength) = (pick(2), pick(2))
                    (d.projectTint, d.pageTint) = (pick(3), pick(4))
                    d.highlightColor = pick(5) == 0 ? .accent : .project
                    let base = look.palette(dark: dark), p = base.designed(by: d)
                    let colors = ProjectColor.allCases.map { CodableColor($0.color).rgb }
                    let s = DesignSurfaces(d, dark: dark, page: base.bg.rgb, card: base.card.rgb, ink: base.ink.rgb,
                                           accent: base.accent.rgb, highlights: colors + [base.accent.rgb], projects: colors)
                    for background in s.all {
                        for text in [p.ink, p.mute, p.accentText] where d.highlightColor == .project {
                            worst = min(worst, text.rgb.contrast(with: background))
                            count += 1
                        }
                    }
                }
            }
        }
        print(String(format: "stress: readability worst %.2f of %d pairs%@", worst, count, worst < 4.49 ? " FAILED" : ""))
    }

    private static func run(app: AppState, themes: ThemeStore, designs: DesignStore, folds: FoldStore, container: ModelContainer,
                            settings: () -> AnyView) async {
        let context = container.mainContext
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Only this process sees these; nothing is written to the user's settings.
        let defaults = UserDefaults.standard
        func style(_ s: OpenStyle) {
            var domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            domain[Prefs.openStyle] = s.rawValue
            defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
        }
        let school = seed(context)
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        func task(_ title: String) -> TaskItem? { tasks.first { $0.title.hasPrefix(title) } }

        await pause(2.5)
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) else {
            print("No window to photograph")
            exit(1)
        }
        window.setContentSize(NSSize(width: 1120, height: 760))
        window.center()

        for start in DesignStart.allCases {
            designs.prefs = start.prefs
            for look in Look.allCases {
                for mode in [Theme.Appearance.light, .dark] {
                    themes.look = look
                    themes.appearance = mode
                    app.go(.today)
                    app.selectedTaskID = task("Call Grandma")?.persistentModelID
                    await shoot(window, "\(start.rawValue)-\(look.rawValue)-\(mode.rawValue)", wait: 0.7)
                }
            }
        }
        themes.look = .clay
        for mode in [Theme.Appearance.light, .dark] {
            themes.appearance = mode
            var odd = DesignPrefs.panels
            odd.cardStyle = .joined
            odd.sidebarStyle = .floating
            odd.sidebarHighlight = .bar
            odd.highlightColor = .project
            odd.alwaysShowDetails = true
            odd.seeThrough = 0.3
            designs.prefs = odd
            await shoot(window, "mixed-joined-\(mode.rawValue)")
            odd = .bold
            (odd.sectionFill, odd.sectionBorder, odd.hoverStrength, odd.selectedStrength) = (1, 1, 1, 1)
            (odd.cardBorder, odd.cardBorderWidth, odd.cardShadow, odd.priorityStrip) = (1, 3, 1, 8)
            (odd.projectTint, odd.pageTint, odd.sidebarFill, odd.highlightColor) = (1, 1, 1, .priority)
            designs.prefs = odd
            await shoot(window, "extreme-\(mode.rawValue)")
            odd = .panels
            (odd.sectionStyle, odd.hoverStyle) = (.line, .tint)
            designs.prefs = odd
            await shoot(window, "line-\(mode.rawValue)")
            designs.prefs = .panels
            let advanced = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 740),
                                    styleMask: [.titled, .closable], backing: .buffered, defer: false)
            advanced.isReleasedWhenClosed = false
            advanced.toolbarStyle = .preference // as in the real Settings window
            advanced.contentView = NSHostingView(rootView: settings())
            advanced.center()
            advanced.orderFront(nil)
            await shoot(advanced, "advanced-design-\(mode.rawValue)", wait: 1.5)
            advanced.close()
        }
        themes.look = .clay
        await photographFolds(app: app, themes: themes, designs: designs, folds: folds, school: school, window: window)
        designs.prefs = .standard
        themes.appearance = .light
        app.go(.today)
        await pause(0.8)
        if let physics = task("Finish the physics") {
            style(.grow)
            app.open(physics)
            await shoot(window, "open-grow")
            app.closeTask()
            style(.beside)
            app.open(physics)
            await shoot(window, "open-beside")
            app.closeTask()
            style(.popup)
            app.open(physics)
            await shoot(window, "open-popup")
            app.closeTask()
        }
        style(.grow)
        app.inlineComposerTick += 1
        await pause(0.6)
        for ch in "Gym every mon 7pm #fit p2" { type(ch, in: window) }
        await shoot(window, "typing")
        for _ in 0..<30 { type("\u{7F}", in: window) }
        window.makeFirstResponder(nil)
        app.go(.upcoming)
        await shoot(window, "upcoming")
        app.go(.project(school.persistentModelID))
        await shoot(window, "project-list")
        school.viewMode = .board
        await shoot(window, "project-board")
        school.viewMode = .list
        app.go(.inbox)
        await shoot(window, "inbox-empty")
        app.go(.progress)
        await shoot(window, "progress")
        app.go(.settings)
        window.setContentSize(NSSize(width: 1120, height: 1180))
        await shoot(window, "settings")
        scroll(window, to: 1)
        await shoot(window, "settings-end")
        scroll(window, to: 0)
        themes.appearance = .dark
        await shoot(window, "settings-dark")
        themes.appearance = .light
        window.setContentSize(NSSize(width: 760, height: 620))
        app.go(.today)
        await shoot(window, "small-window")
        window.setContentSize(NSSize(width: 1120, height: 760))
        if let done = task("Read chapter") {
            app.toggle(done, in: context)
            await pause(0.35)
            await shoot(window, "completing", wait: 0)
            await shoot(window, "completed-toast", wait: 1.5)
        }
        themes.look = nil
        await shoot(window, "custom-theme")
        themes.look = .clay
        await checkKeys(app: app, window: window)
        await checkRevealing(app: app, task: task("Finish the physics"), window: window)
        await checkFolds(app: app, folds: folds, school: school, window: window)
        SampleData.stress(count: 1000, in: context)
        let clock = ContinuousClock()
        let begun = clock.now
        themes.look = .clay
        app.go(.upcoming)
        await pause(0.05)
        print("stress: first layout of 1,000 tasks took \(clock.now - begun)")
        await shoot(window, "stress")
        measureScrolling(window)
        await shoot(window, "stress-end")
        print("done")
    }

    /// Panels and Open, turn about, in the same process.
    private static func compareScrolling(app: AppState, themes: ThemeStore, designs: DesignStore, context: ModelContext) async {
        _ = seed(context)
        await pause(2)
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) else { exit(1) }
        window.setContentSize(NSSize(width: 1120, height: 760))
        themes.look = .clay
        themes.appearance = .light
        SampleData.stress(count: 1000, in: context)
        for name in ["panels", "open", "panels", "open"] {
            designs.prefs = name == "open" ? .open : .panels
            app.go(.today)
            await pause(0.7)
            app.go(.upcoming)
            await pause(1.2)
            measureScrolling(window, name: name)
        }
    }

    private static func scroller(_ view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        if let found = view as? NSScrollView, (found.documentView?.frame.height ?? 0) > found.contentSize.height + 1,
           found.frame.width > 400 { return found }
        for child in view.subviews { if let found = scroller(child) { return found } }
        return nil
    }

    private static func scroll(_ window: NSWindow, to fraction: Double) {
        guard let s = scroller(window.contentView), let document = s.documentView else { return print("scroll: nothing to scroll") }
        let y = (document.frame.height - s.contentSize.height) * fraction
        s.contentView.scroll(to: NSPoint(x: 0, y: document.isFlipped ? y : document.frame.height - s.contentSize.height - y))
        s.reflectScrolledClipView(s.contentView)
    }

    /// Scrolls steadily through 1,000 tasks and reports how long each frame's work takes.
    private static func measureScrolling(_ window: NSWindow, name: String = "") {
        guard let s = scroller(window.contentView) else { return print("stress: nothing to scroll") }
        var times: [Double] = []
        for _ in 0..<240 {
            let begun = CACurrentMediaTime()
            s.contentView.scroll(to: NSPoint(x: 0, y: s.contentView.bounds.origin.y + 60))
            s.reflectScrolledClipView(s.contentView)
            RunLoop.main.run(mode: .default, before: .now)
            window.contentView?.layoutSubtreeIfNeeded()
            CATransaction.flush()
            times.append((CACurrentMediaTime() - begun) * 1000)
        }
        times.sort()
        print(String(format: "stress: %@ scroll step median %.1f ms, 95th %.1f ms, worst %.1f ms", name, times[120], times[228], times[239]))
    }

    /// Groups open and closed, in every starting point.
    private static func photographFolds(app: AppState, themes: ThemeStore, designs: DesignStore, folds: FoldStore,
                                        school: Project, window: NSWindow) async {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let later = school.sortedSections.last
        let keys = ["today.earlier", FoldKeys.day("upcoming", tomorrow)]
        for key in keys { folds.close(key) }
        later?.isCollapsed = true
        for start in DesignStart.allCases {
            designs.prefs = start.prefs
            for mode in [Theme.Appearance.light, .dark] {
                themes.appearance = mode
                for (name, place) in [("today", Destination.today), ("upcoming", .upcoming), ("project", .project(school.persistentModelID))] {
                    app.go(place)
                    await shoot(window, "folds-\(start.rawValue)-\(name)-\(mode.rawValue)", wait: 0.7)
                }
            }
        }
        for key in keys { folds.open(key) }
        later?.isCollapsed = false
    }

    /// Presses the real arrows with the mouse.
    private static func checkFolds(app: AppState, folds: FoldStore, school: Project, window: NSWindow) async {
        var results: [String] = []
        func expect(_ name: String, _ ok: Bool) { results.append("\(name) \(ok ? "ok" : "FAILED")") }
        func press(_ label: String) async -> Bool {
            let done = await click("arrow " + label, in: window)
            await pause(0.7)
            return done
        }
        app.go(.today)
        await pause(0.8)
        let all = app.visibleTaskIDs
        app.detailTaskID = all.first
        app.selectedTaskID = all.first
        expect("arrow pressed", await press("Earlier"))
        expect("closing hides the task", app.visibleTaskIDs == Array(all.dropFirst()))
        expect("closing lets go of it", app.detailTaskID == nil && app.selectedTaskID == nil)
        expect("arrow pressed again", await press("Earlier"))
        expect("opening brings it back", app.visibleTaskIDs == all)
        folds.close("today.today")
        await pause(0.5)
        expect("today closes", app.visibleTaskIDs.count == 1)
        app.inlineComposerTick += 1
        await pause(0.6)
        for ch in "Water the plants" { type(ch, in: window) }
        (window.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await pause(0.8)
        expect("adding a task opens it", !folds.isClosed("today.today") && app.visibleTaskIDs.count == all.count + 1)
        window.makeFirstResponder(nil)
        app.go(.project(school.persistentModelID))
        await pause(0.8)
        let before = app.visibleTaskIDs.count
        expect("section arrow pressed", await press("Later"))
        expect("section closes", school.sortedSections.last?.isCollapsed == true && app.visibleTaskIDs.count < before)
        school.sortedSections.last?.isCollapsed = false
        print("stress: arrows: " + results.joined(separator: ", "))
    }

    /// Clicks the middle of a marked view with the mouse.
    private static func click(_ name: String, in window: NSWindow) async -> Bool {
        guard let frame = marks[name]?.frame, let view = window.contentView else { return false }
        let point = view.convert(NSPoint(x: frame.midX, y: view.isFlipped ? frame.midY : view.bounds.height - frame.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let e = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                             pressure: type == .leftMouseDown ? 1 : 0) else { return false }
            NSApp.postEvent(e, atStart: false)
            await pause(0.08)
        }
        return true
    }

    /// A clicked reminder or search result changes page and opens its task in one go.
    private static func checkRevealing(app: AppState, task: TaskItem?, window: NSWindow) async {
        guard let task else { return print("stress: revealing FAILED, no task") }
        var results: [String] = []
        func record(_ name: String) {
            let set = app.detailTaskID == task.persistentModelID, drawn = marks["open task"] != nil
            results.append("\(name) \(set && drawn ? "ok" : "FAILED (kept \(set), drawn \(drawn), listed \(app.visibleTaskIDs.contains(task.persistentModelID)))")")
        }
        app.go(.upcoming)
        await pause(1)
        app.reveal(task)
        await pause(1.2)
        record("from another page")
        await shoot(window, "reveal", wait: 0)
        app.closeTask()
        await pause(0.6)
        app.reveal(task)
        await pause(1.2)
        record("on the same page")
        app.go(.today)
        await pause(1)
        task.section?.isCollapsed = true
        app.reveal(task)
        await pause(1.2)
        record("from a closed section")
        app.closeTask()
        await pause(0.5)
        print("stress: revealing: " + results.joined(separator: ", "))
    }

    private static func checkKeys(app: AppState, window: NSWindow) async {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        app.go(.today)
        window.makeFirstResponder(nil)
        await pause(0.8)
        guard NSApp.keyWindow === window else { return print("stress: keys not checked, the window isn't active") }
        func press(_ code: UInt16, _ text: String) async {
            if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                        windowNumber: window.windowNumber, context: nil, characters: text,
                                        charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) {
                NSApp.postEvent(e, atStart: false)
            }
            await pause(0.5)
        }
        var results: [String] = []
        func expect(_ name: String, _ ok: Bool) { results.append("\(name) \(ok ? "ok" : "FAILED")") }
        await press(125, "\u{F701}")
        expect("down", app.selectedTaskID == app.visibleTaskIDs.first && app.selectedTaskID != nil)
        await press(125, "\u{F701}")
        expect("down again", app.visibleTaskIDs.count > 1 && app.selectedTaskID == app.visibleTaskIDs[1])
        await press(36, "\r")
        expect("return opens", app.detailTaskID == app.selectedTaskID)
        await press(53, "\u{1B}")
        expect("esc closes", app.detailTaskID == nil)
        await press(49, " ")
        expect("space completes", !app.pendingCompletion.isEmpty || app.toast != nil)
        app.undoToast()
        await press(5, "g")
        await press(32, "u")
        expect("g u", app.destination == .upcoming)
        print("stress: keys: " + results.joined(separator: ", "))
    }

    private static func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private static func type(_ character: Character, in window: NSWindow) {
        guard let editor = window.firstResponder as? NSTextView else { return }
        if character == "\u{7F}" { editor.deleteBackward(nil) } else { editor.insertText(String(character), replacementRange: editor.selectedRange()) }
    }

    private static func shoot(_ window: NSWindow, _ name: String, wait: Double = 0.9) async {
        await pause(wait)
        let file = folder.appending(path: "\(name).png")
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        tool.arguments = ["-x", "-o", "-l\(window.windowNumber)", file.path]
        try? tool.run()
        while tool.isRunning { await pause(0.05) }
        if !FileManager.default.fileExists(atPath: file.path), let view = window.contentView,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: file)
            print("\(name): drawn without screen capture")
        } else {
            print("\(name): ok")
        }
    }

    /// The same made-up tasks as the design preview.
    private static func seed(_ context: ModelContext) -> Project {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ n: Int, _ hour: Int = 0) -> Date {
            let d = calendar.date(byAdding: .day, value: n, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: d) ?? d
        }
        let school = Project(name: "School", color: .blue), personal = Project(name: "Personal", color: .orange)
        let fitness = Project(name: "Fitness", color: .green)
        for (i, project) in [school, personal, fitness].enumerated() {
            project.sortIndex = Double(i)
            context.insert(project)
        }
        let week = TaskSection(name: "This week", project: school), later = TaskSection(name: "Later", project: school)
        week.sortIndex = 0
        later.sortIndex = 1
        context.insert(week)
        context.insert(later)
        var order = 0.0
        @discardableResult
        func add(_ title: String, _ project: Project, _ due: Date?, timed: Bool = false, p: Int = 4,
                 section: TaskSection? = nil, every: String? = nil, notes: String = "") -> TaskItem {
            let t = TaskItem(title: title, project: project, section: section, dueDate: due, hasTime: timed, priority: p,
                             recurrence: every.flatMap(RecurrenceRule.init))
            t.notes = notes
            t.sortIndex = order
            order += 1
            context.insert(t)
            return t
        }
        add("Return library book", personal, day(-1))
        let physics = add("Finish the physics lab report", school, day(0), p: 1, section: week,
                          notes: "The graph needs units on both axes. Section 3 is still in bullet points.")
        for (i, name) in ["Method", "Results", "Discussion", "Check references"].enumerated() {
            let sub = TaskItem(title: name, project: school, section: week, parent: physics)
            sub.isDone = i < 2
            sub.sortIndex = Double(i)
            context.insert(sub)
        }
        context.insert(TaskComment(text: "Mr Tan said two pages is enough.", task: physics))
        add("Call Grandma", personal, day(0, 23), timed: true, p: 2, every: "every sun")
        add("Push day", fitness, day(0, 23), timed: true, every: "every week")
        add("Read chapter 4 of History", school, day(0), section: week)
        add("Maths worksheet 3", school, day(1), p: 2, section: week)
        add("Buy a birthday present for Maya", personal, day(2), p: 3)
        add("English essay: first draft", school, day(3), p: 1, section: week)
        add("Revise for the chemistry quiz", school, day(5), p: 2, section: later)
        add("Pick a topic for the science fair", school, day(9), section: later)
        add("Plan the summer trip", personal, nil)
        for (back, count) in [4, 6, 5, 7, 5, 6, 3].reversed().enumerated() {
            for _ in 0..<count {
                let log = CompletionLog(title: "Sample", taskUUID: nil)
                log.date = back == 0 ? .now : day(-back, 12)
                context.insert(log)
            }
        }
        try? context.save()
        return school
    }
}

/// Tells the checks where a view is. Does nothing in normal use.
struct SnapshotMark: ViewModifier {
    let name: String
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        if Snapshot.isRequested {
            content.background {
                GeometryReader { g in
                    let frame = g.frame(in: .global)
                    Color.clear
                        .onChange(of: frame, initial: true) { _, new in Snapshot.marks[name] = (owner, new) }
                        .onDisappear { if Snapshot.marks[name]?.owner == owner { Snapshot.marks[name] = nil } }
                }
            }
        } else {
            content
        }
    }
}

/// `Tidal --check-store`: opens the real database the way the app does, prints what's inside, and quits.
/// Used to prove that a database from an older version opens with everything intact.
@MainActor
enum StoreCheck {
    static var isRequested: Bool { CommandLine.arguments.contains("--check-store") }

    static func run() -> Never {
        // A context doesn't keep its container alive, so hold on to it until the end.
        let container = TidalStore.makeContainer()
        let context = container.mainContext
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>(sortBy: [SortDescriptor(\.title)]))) ?? []
        print("tasks: \(tasks.count)")
        for t in tasks {
            let due = t.dueDate.map { $0.formatted(.iso8601) } ?? "-"
            print("\(t.title) | \(t.project?.name ?? "-") | p\(t.priority) | \(due) | \(t.hasTime) | \(t.recurrenceText ?? "-") | \(t.notes) | \(t.reminder)")
        }
        for s in (try? context.fetch(FetchDescriptor<TaskSection>())) ?? [] {
            print("section: \(s.name) | \(s.project?.name ?? "-") | \(s.isCollapsed ? "closed" : "open")")
        }
        withExtendedLifetime(container) {}
        exit(0)
    }
}
