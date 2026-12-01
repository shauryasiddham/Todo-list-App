<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Tidal icon">
</p>

<h1 align="center">Tidal</h1>

<p align="center">A calm, fast, native to-do app for macOS 26. Liquid Glass, natural-language quick add, and a memory footprint measured in tens of megabytes, not hundreds.</p>

---

## Why

Electron-based task apps ship a whole Chromium browser and routinely sit at 300–700 MB of RAM.
Tidal is pure SwiftUI + SwiftData: no web views, no bundled runtime, no network. It should idle around **30–50 MB**.

## Features

- **Liquid Glass look**: floating glass sidebar, glass toolbar, and a floating glass quick-add bar. It follows light/dark mode automatically.
- **Smart lists**:
  - **Inbox**: tasks with no group and no date.
  - **Today**: tasks due today, with overdue ones on top.
  - **Upcoming**: grouped by day.
  - **Anytime**: every open task.
  - **Logbook**: completed tasks, grouped by day.
- **Groups**: your own projects, each with a colour and SF Symbol, plus optional **sections** inside a group.
- **Natural-language quick add**: type `Gym tomorrow 7am #health !2` and the date, group and priority are picked out live as chips while you type.
- **Satisfying completion**: the circle fills with a spring and the trackpad gives a soft haptic tap. The task lingers about a second so you can click again to undo, then glides into the Logbook. The delay can be changed in Settings.
- **Drag & drop**:
  - Reorder tasks and groups.
  - Drop tasks onto a group to file them, onto **Today**/**Upcoming** to schedule them, onto **Inbox** to unfile them, or onto **Logbook** to complete them.
  - Drop onto a section header to move a task into that section.
- **Inspector** (⌥⌘I): notes, date and time, group, section and priority.
- **Undo everything** with ⌘Z.
- **Accent colour of your choice** (Settings → Appearance): System, Ocean, Iris, Mint, Coral or Amber.
- **Local only**: one SQLite file at `~/Library/Application Support/Tidal/Tidal.store`.

## Quick-add syntax

| Type | Meaning |
| --- | --- |
| `today`, `tonight`, `tomorrow` / `tmrw` | that day (tonight = 8 PM) |
| `fri`, `friday`, `this fri`, `next fri` | the coming Friday / the one after today |
| `weekend`, `next week`, `next month` | Saturday / next Monday / the 1st |
| `in 3 days`, `in a week`, `in 2 months` | relative dates |
| `dec 5`, `5 dec`, `december 5th`, `5th of december 2027` | calendar dates (past dates roll to next year) |
| `7am`, `7 pm`, `7:30pm`, `19:30`, `noon` | times; a bare time that has already passed means tomorrow |
| `on` / `at` / `by` / `due` before any of the above | swallowed, so `meet bob on fri at 3pm` works |
| `#work`, `#side-project` | file into a group (matches ignoring case and spaces, and creates the group if it doesn't exist) |
| `!1` `!2` `!3` (or `!!!` `!!`) | priority high / medium / low |

In the **Today** list, new tasks default to today. Inside a **group**, they default to that group.

## Keyboard

| Keys | Action |
| --- | --- |
| ⌘N | Focus quick add |
| ↩ | Add the task |
| Esc | Clear quick add, then leave it |
| ⌘1 … ⌘5 | Inbox, Today, Upcoming, Anytime, Logbook |
| ↑ ↓ | Move selection |
| Space | Complete / un-complete the selected task |
| ⌫ | Delete the selected task |
| Double-click / ↩ on a task | Open it in the inspector |
| ⌥⌘I | Toggle inspector |
| ⇧⌘N | New group |
| ⌘Z / ⇧⌘Z | Undo / redo |
| ⌘, | Settings |
| Tidal → Check for Updates… | Check right now |

## Build & run

Requirements: **macOS 26 (Tahoe)** and **Xcode 26** (or its Command Line Tools).

```bash
git clone <this repo> && cd Todo-list-App
./scripts/bundle.sh --install     # builds a release Tidal.app, installs to ~/Applications and opens it
```

Or open it in Xcode:

```bash
open Package.swift                # then pick the "Tidal" scheme and press ⌘R
```

CI (`.github/workflows/ci.yml`) builds the app and runs the tests on every push.

Run the parser tests:

```bash
swift test
```

## Automatic updates

Tidal checks GitHub Releases at launch and once a day; that's one small request per check. When a newer version exists, a glass banner appears with **What's New**, **Later** (or **Skip This Version**) and **Update & Relaunch**. Updating:

1. Downloads `Tidal.zip`.
2. Verifies it against the published SHA-256 checksum and the code signature.
3. Swaps the app in place and reopens it.

Your tasks aren't touched: they live in Application Support, not inside the app.

You can also use **Tidal → Check for Updates…** at any time. Turn automatic checks off in **Settings → Updates**.

**Publishing a new version**

```bash
./scripts/release.sh 1.1.0
```

That tags the commit and pushes the tag. Then `.github/workflows/release.yml` builds Tidal.app on a macOS 26 runner and attaches `Tidal.zip` and its checksum to a new GitHub release. Every installed copy picks the release up within a day.

> The updater reads releases anonymously, so **the repository must be public** (Settings → General → Danger Zone → Change visibility).
> Updates only run in the bundled app (`build/Tidal.app` or the copy in `~/Applications`), never under `swift run` or Xcode.
> Keep Tidal somewhere you can write to, such as `~/Applications`, so it can replace itself.

## Checking memory and smoothness

1. Build with `./scripts/bundle.sh --install`.
2. Use **Developer → Add 1,000 Sample Tasks** to stress it. **Remove Sample Tasks** cleans up afterwards.
3. Open **Activity Monitor** and look at Tidal's *Memory* column.
4. For frame pacing, open the app in **Instruments → Animation Hitches** and scroll through *Anytime*.

## Project layout

```
Package.swift
Sources/
  TidalCore/            Pure-Foundation logic, unit tested
    QuickAddParser.swift    natural-language → title, date, time, #group, !priority
    DueFormatter.swift      "Today", "Tomorrow", "Friday", "Dec 5" labels
  Tidal/                The macOS app
    TidalApp.swift          app, windows, menu commands
    AppState.swift          selection, inspector, completion undo window
    Model/                  SwiftData models, smart-list queries, sample data
    Views/                  sidebar, list, rows, quick-add bar, inspector, settings
    Design/Theme.swift      the shared spring, accents, group colours
Tests/TidalCoreTests/   parser + formatter tests
Resources/              Info.plist and the app icon
scripts/bundle.sh       release build → signed .app bundle
```

## Why it stays light

- The UI is native SwiftUI on AppKit, with no embedded browser.
- Only the visible list's tasks are fetched. Every list is a SwiftData query with a predicate, and the Logbook is capped.
- Rows are lazily created by `List`, and observation means only the row that changed re-renders.
- There are no timers: "Today" only updates when macOS posts the day-changed notification.
- Date formatters are cached, and the quick-add parser is a tiny hand-written tokenizer with no regex engine.
- The only image is the app icon. Everything else is SF Symbols.
