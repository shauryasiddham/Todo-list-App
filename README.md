<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" alt="Tidal icon">
</p>

<h1 align="center">Tidal</h1>

<p align="center">A calm to-do app for macOS 26. Clear sections, one input, and reminders before every deadline.</p>

---

## What it is

Tidal is a native to-do app that stays out of the way. Each task is its own card. At rest a card shows its title and
anything pressing; point at it and the rest appears.

### Four looks
**Clay** (warm paper and ink, the default), **Ink** (black and white), **Tide** (mist and deep green) and **Dusk**
(plum and rose), each in light, dark or auto. Pick one in Settings (⌘,).

### Opening a task
Choose how: it **grows in place**, **slides in beside** the list, or opens as a **pop-up**.

### Reminders
The due date is the deadline. Tidal reminds you before it, even when the app is closed:

| Task | Reminders |
| --- | --- |
| With a date | 6 PM the evening before, 9 AM on the day |
| With a time | 1 hour before, and at the time |
| Priority 1 | also 3 days before |
| Missed | once, the next morning |

Change the hours in Settings, or pick **Remind me** on any task. Notifications have **Done** and **Snooze 1 Hour**.

### Everything else
- **Today, Upcoming, Inbox, Completed**, and projects with sub-projects, sections, list and board views.
- An arrow on every section and day shows or hides its tasks, and Tidal remembers what you closed.
- Sub-tasks, notes, comments, priorities and repeating tasks.
- Karma, streaks and a daily goal.
- Drag tasks onto days, projects or sections. Drag projects to reorder; hold ⌥ while dropping to nest one.

### Quick add that understands you
Type naturally. Recognised parts are underlined as you type.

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

### Make it yours
Start from **Open** (just cards on a page, the default), **Panels** (divided sections) or **Bold**. Then fine-tune it in
**Settings → Advanced… → Design**, with a live preview:

- **Sections:** none, line, panel or outlined; background, border, corners, spacing, header strip and task count.
- **Highlights:** what happens when you point at or select a task, how strongly, and in which colour.
- **Cards:** separate or joined rows, opacity, borders, shadow, priority strip and project colour.
- **Sidebar:** plain, panel or floating; icons, project colours and how the current page is marked.
- **Page:** background tint and a see-through window.

Save any setup as your own style. Text stays readable at every setting. The other Advanced tabs hold custom themes,
sizes, sidebar order, motion, sounds and completion effects.

### Keyboard
| Keys | Action |
| --- | --- |
| ⌘N or `q` | New task |
| ⌘K or `/` | Search |
| ⌘1–4, or `g` then `t` / `u` / `i` / `c` | Today, Upcoming, Inbox, Completed |
| ↑ ↓ | Walk through tasks |
| Return or `e` | Open the task |
| Space | Complete it |
| `1`–`4` | Set its priority |
| `t` / `m` | Due today / tomorrow |
| ⌫ | Delete it (with Undo) |
| Esc | Close the open task |
| ⌘, | Settings |
| ⌃⌘S | Show or hide the sidebar |
| ⇧⌘B | List ↔ Board |
| ⇧⌘P | Progress |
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

Tidal checks GitHub Releases at launch and once a day; that's one small request per check. When a newer version exists, a banner appears with **What's New**, **Later** (or **Skip This Version**) and **Update & Relaunch**. Updating:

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
4. For frame pacing, open the app in **Instruments → Animation Hitches** and scroll through *Upcoming*.

## Project layout

```
Sources/TidalCore/     quick-add parser, recurrence, Karma, version/update logic, import format (unit tested)
Sources/Tidal/
  Model/               Project, TaskSection, TaskItem, TaskComment, CompletionLog (SwiftData)
  Theme/               Theme model + presets, ThemeStore, prefs, effects & sounds
  Calm/                pages, task cards, open-task view, input, sidebar, settings page
  Reminders/           notification scheduling
  Views/               search, project editor, templates, small shared controls
  Views/Settings/      the Advanced settings window
  Updates/             GitHub Releases auto-updater
  Import/              import-folder watcher (tasks from other tools)
```

## Why it stays light

- The UI is native SwiftUI on AppKit, with no embedded browser.
- Only the visible list's tasks are fetched. Every list is a SwiftData query with a predicate, and the Logbook is capped.
- Cards are created lazily, and observation means only the row that changed re-renders.
- There are no timers: "Today" only updates when macOS posts the day-changed notification.
- Date formatters are cached, and the quick-add parser is a tiny hand-written tokenizer with no regex engine.
- The only image is the app icon. Everything else is SF Symbols.
