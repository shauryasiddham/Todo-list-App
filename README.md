<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Tidal icon">
</p>

<h1 align="center">Tidal</h1>

<p align="center">A Todoist-style task manager for macOS 26 — Liquid Glass, deeply themeable, and a memory footprint in tens of megabytes, not hundreds.</p>

---

## What it is

Tidal is a **Todoist-style task manager**, rebuilt natively for macOS 26 with Liquid Glass. It's fully themeable and stays light at around 40–60 MB of RAM.

### Organise like Todoist
- **Inbox, Today, Upcoming, Completed.**
  - Today puts overdue tasks on top, with a one-click **Reschedule**.
  - Upcoming has a **week strip** and a continuous day-by-day list. Drop a task on a day to move it there.
- **Projects with sub-projects**, colours, favourites and archiving. Drag to reorder, and hold ⌥ while dropping to nest one project inside another.
- **Sections** that you can collapse, rename, or drop tasks onto.
- **List or Board view** for any project. In Board view, sections become columns of glass cards that you drag between.
- **Sub-tasks** (shown with progress), **descriptions**, and **comments** (Markdown).
- **Priorities P1–P4**, shown as a tinted checkbox ring.
- **Recurring tasks**: completing one moves it to its next date, as in Todoist.

### Quick add that understands you
Type naturally. Recognised parts are coloured *as you type*.

| Type | Meaning |
| --- | --- |
| `today`, `tomorrow`, `fri`, `next week`, `dec 5`, `in 3 days` | due date |
| `7am`, `5:30pm`, `19:00`, `noon` | time |
| `every day`, `every weekday`, `every mon and thu`, `every other week`, `every 15th`, `daily`, `monthly` | repeat |
| `#Work` | project (it's created if it doesn't exist) |
| `/Meetings` | section |
| `p1` `p2` `p3` `p4` | priority |

Example: `Call mom every sun 6pm #Personal p1`

### Templates (⇧⌘T)
There are 12 ready-made projects:
- **Fitness:** Push/Pull/Legs workout, Couch to 5K.
- **School:** Homework tracker (as a board), Exam prep, Essay / research paper.
- **Learning:** Learn a new skill, Learn a language, Reading list.
- **Life:** Weekly review, Morning routine, Travel packing, Meal prep.

Each comes with sections, recurring tasks and sub-task checklists. Pick one, rename it, choose a colour, and go.

### Per-project themes
Each project can use the **app theme**, **Auto** (built from the project's colour), or **any saved theme**. Opening a project cross-fades the whole window to its theme, so School can be blue and Personal orange. To change it, right-click the project and choose **Theme**, or use the project editor.

### Karma & productivity
- Daily and weekly goals, a goal ring, streaks, and Karma levels from Beginner to Enlightened.
- Charts of the last 7 days and last 4 weeks.
- Days off that don't break your streak.
- Optional confetti when you hit your goal.

### Make it yours (Settings)
- **Themes:**
  - Presets: Glass Light, Glass Dark, Midnight, Aurora, Paper, Mono and Sakura.
  - Or build your own: solid, gradient or **photo** background (with blur and dim), accent colour, glass level (off, frosted or Liquid Glass), font (SF, Rounded, New York serif or Mono), text size, corner radius, and density.
  - Export and import themes as `.tidaltheme` files.
- **Style:** choose **Fluid** (translucent glass) or **Crisp** (solid panels, hairline borders, soft shadows and snappy motion). There are four Crisp presets: Crisp Light, Crisp Dark, Graphite and Slate.
- **Surfaces & borders:** sidebar, card and panel colours, surface opacity, border width, colour and strength, and shadow depth.
- **Motion:** speed (relaxed to snappy), bounce (solid to springy), and Reduce motion. There's a live preview.
- **Typography:** heading font and weight, body font, text size, letter spacing and line spacing.
- **Sizes:** sliders with a live preview for:
  - **Sidebar:** width, row spacing, icon size, text size.
  - **Task list:** content width, row spacing, checkbox size, title size, details size, sub-task indent.
  - **Board:** column width, card padding, card spacing.
  - **Other:** page title size, task window size, corner radius for cards, panels and chips.
- **Sidebar:** reorder or hide any block.
- **Rows:** choose whether rows show the description, project, sub-task progress and comment count.
- **Effects:**
  - Completion animation: confetti, ripple, fade-and-slide, or none.
  - Sound: Pop, Ding, Glass, Soft, or none.
  - Trackpad haptic.
  - How long a checked task lingers so you can undo.

### Keyboard
| Keys | Action |
| --- | --- |
| ⌘N or `q` | Quick add |
| ⌥⌘N | Add a task in the current list |
| ⌘K or `/` | Search |
| ⌘1–4, or `g` then `i` / `t` / `u` / `c` | Inbox, Today, Upcoming, Completed |
| `1`–`4` | Set priority (on the hovered task) |
| `t` / `m` | Due today / tomorrow (on the hovered task) |
| `e` | Open the hovered task |
| Space | Complete the hovered task |
| ⌫ | Delete the hovered task |
| ⇧⌘B | List ↔ Board |
| ⇧⌘P | Productivity |
| ⇧⌘T | New project from a template |
| ⌘Z | Undo |

Try **Developer → Add Sample Data** to see it all filled in.

## Importing tasks from other tools

Tidal watches `~/Library/Application Support/Tidal/Import/` while it runs (every 20 seconds, and at launch).
Any tool can add tasks by dropping a `.json` file there:

```json
{
  "version": 1,
  "tasks": [
    { "id": "gmail-18c2f9a0-0", "text": "Maths worksheet 3 fri #School p2", "notes": "From: Mr Tan" },
    { "id": "gmail-18c2f9a0-1", "text": "Bring PE attire tomorrow" }
  ]
}
```

- `text` is ordinary quick-add text: dates, times, `#project`, `/section`, `p1`–`p4` and `every …` all work.
  Tasks without a `#project` go to the Inbox.
- `id` must be stable. Each `id` is added **once**; sending it again is ignored, so re-running a script never
  duplicates tasks. Imported ids are remembered in `Tidal/import-ledger.json` for about a year.
- `notes` is optional and becomes the task's description.
- Write the file under a temporary name (e.g. `batch.json.tmp`) and rename it to `.json` when done, so Tidal never
  reads it half-written.
- Imported files are deleted. A file that can't be read is moved to `Import/Failed/` with a `.txt` note saying why.
  A file with any invalid task is rejected whole. Limits: 200 tasks per file, 500 characters per `text`.

**Developer → Show Import Folder** opens it in Finder; **Developer → Import Tasks Now** checks immediately.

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
2. Use **Developer → Add 1,000 Stress-Test Tasks** to stress it. **Remove Sample Data** cleans up afterwards.
3. Open **Activity Monitor** and look at Tidal's *Memory* column.
4. For frame pacing, open the app in **Instruments → Animation Hitches** and scroll through *Anytime*.

## Project layout

```
Sources/TidalCore/     quick-add parser, recurrence, Karma, version/update logic, import format (unit tested)
Sources/Tidal/
  Model/               Project, TaskSection, TaskItem, TaskComment, CompletionLog (SwiftData)
  Theme/               Theme model + presets, ThemeStore, prefs, effects & sounds
  Views/Sidebar/       sidebar, project tree, editors, search
  Views/List/          task rows, sections, composer rows, project screen
  Views/Board/         board columns and cards
  Views/Upcoming/      Today, Upcoming (week strip), Completed
  Views/Detail/        task detail sheet
  Views/Shared/        priority check, date chips, highlighting field, composer
  Views/Productivity/  Karma chip and charts
  Views/Settings/      theme editor and other settings
  Updates/             GitHub Releases auto-updater
  Import/              import-folder watcher (tasks from other tools)
```

## Why it stays light

- The UI is native SwiftUI on AppKit, with no embedded browser.
- Only the visible list's tasks are fetched. Every list is a SwiftData query with a predicate, and the Logbook is capped.
- Rows are lazily created by `List`, and observation means only the row that changed re-renders.
- There are no timers: "Today" only updates when macOS posts the day-changed notification.
- Date formatters are cached, and the quick-add parser is a tiny hand-written tokenizer with no regex engine.
- The only image is the app icon. Everything else is SF Symbols.
