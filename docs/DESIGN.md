# Quick Capture — design contract

A menu bar Mac app. Press **⌃⌥Space** (Control+Option+Space) anywhere → a small floating box appears.
Type one thought, press **Return** → it is filed automatically. **Esc** closes.

## Routing (decided by Paul)
Rules, applied to the trimmed text, first match wins:
1. Contains `http://`, `https://` or `www.` → **link**
2. Lowercased text starts with `todo` or text starts with `-` → **task**
3. Everything else → **idea**

A segmented picker (Idea / Task / Link) under the box shows the auto choice live while typing.
If the user clicks the picker, their choice sticks (auto-routing stops for that capture).

## Destinations
| Destination | Where | Format |
|---|---|---|
| idea | `~/Notes/ideas/idea-YYYY-MM-DD-HHMMSS.md` (Backburner folder) | file body = trimmed text + `\n`. If the name exists, add `-1`, `-2`, … before `.md` |
| task | Apple Reminders, **default list** (EventKit) | title = `Router.cleanTaskTitle(text)` |
| link | BOTH `~/Notes/read-later.md` AND `~/Documents/Obsidian Vault/Read Later.md` | append one line: `- [ ] YYYY-MM-DD <trimmed text>\n`. If the file is missing, create it starting with `# Read Later\n\n` |

Dates use the local time zone (Hawaii). Never overwrite or delete existing files; only create new idea files and append to read-later files. Create missing parent folders.

## Runtime
- Swift 6 package, macOS 14+. `swift build`, `swift test` from repo root.
- Core = Foundation only (no AppKit/SwiftUI/EventKit) so it is unit-testable.
- App bundle: `scripts/make_app.sh` → `/Applications/Quick Capture.app`, `LSUIElement` true (no Dock icon), bundle id `com.paulmili.quick-capture`, `NSRemindersFullAccessUsageDescription` + `NSRemindersUsageDescription` set, ad-hoc signed (`codesign --force --deep -s -`).

## Core API (`Sources/QuickCaptureCore`) — exact signatures
```swift
public enum Destination: String, CaseIterable, Sendable { case idea, task, link }

public enum Router {
    public static func route(_ text: String) -> Destination
    /// "todo: buy milk" -> "buy milk", "- call mom" -> "call mom", "TODO buy x" -> "buy x".
    /// Strips leading whitespace, a leading "todo" (any case) followed by optional ":" ,
    /// or a leading "-"; then trims. If the result is empty, returns the trimmed original.
    public static func cleanTaskTitle(_ text: String) -> String
}

public struct Paths: Sendable {
    public let ideasDir: URL            // <home>/Notes/ideas
    public let readLaterFiles: [URL]    // [<home>/Notes/read-later.md, <home>/Documents/Obsidian Vault/Read Later.md]
    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser)
}

public struct IdeaWriter: Sendable {
    public let dir: URL
    public init(dir: URL)
    /// Writes a new idea file; returns its URL. Throws CaptureError.empty for blank text.
    public func write(_ text: String, now: Date = Date()) throws -> URL
}

public struct LinkWriter: Sendable {
    public let files: [URL]
    public init(files: [URL])
    /// Appends the line to every file. Throws CaptureError.empty for blank text.
    public func append(_ text: String, now: Date = Date()) throws
}

public protocol TaskSink: Sendable {
    func addTask(title: String) async throws
}

public enum CaptureError: Error, Equatable { case empty }

public struct CaptureService: Sendable {
    public init(paths: Paths, taskSink: any TaskSink)
    /// Saves text to the destination; returns a short confirmation:
    /// idea -> "Saved idea", task -> "Added to Reminders", link -> "Saved to Read Later"
    public func save(_ text: String, to destination: Destination, now: Date = Date()) async throws -> String
}
```

## App (`Sources/QuickCaptureApp`)
- `@main` SwiftUI App with `MenuBarExtra` (SF Symbol `square.and.pencil`) menu: "New Capture  ⌃⌥Space", "Open Ideas Folder", "Open Read Later", divider, "Quit Quick Capture".
- Global hotkey ⌃⌥Space (controlKey | optionKey) via Carbon `RegisterEventHotKey` (needs no Accessibility permission).
- Floating `NSPanel` (non-activating style not required; must take key focus), centered near top of screen, ~560pt wide, native look (`.regularMaterial`), multi-line `TextField(axis: .vertical)` lineLimit 1...4, segmented Picker bound to Destination, Return saves (Shift+Return = newline not required), Esc closes, shows the confirmation for ~0.8 s then hides. Errors shown inline in red, box stays open.
- `RemindersSink: TaskSink` using EventKit: `requestFullAccessToReminders()`, `defaultCalendarForNewReminders()`.

## File ownership (one owner per file)
| Files | Owner |
|---|---|
| `Package.swift`, `docs/*`, `Tests/QuickCaptureCoreTests/SmokeTests.swift` | lead (Hermes) |
| `Sources/QuickCaptureCore/*.swift`, `Tests/QuickCaptureCoreTests/*Tests.swift` (except SmokeTests) | OpenCode |
| `Sources/QuickCaptureApp/*.swift`, `scripts/make_app.sh` | Claude Code |

## Rules for agents
- Read this file first. Edit only your own files.
- Tests must use a temp directory (`FileManager.default.temporaryDirectory` + UUID), never the real `~/Notes` or Obsidian vault.
- Commit with explicit paths (`git add <files>`), never `git add -A`. Never push. Work on branch `feature/quick-capture`.
- Don't run `swift build` while the other agent is building (shared `.build` lock); if you get a lock error, wait and retry.

---
# Phase 2: Today view (decided by Paul)

Clicking the ✏️ menu bar icon opens a **Today panel** (`MenuBarExtra` with `.menuBarExtraStyle(.window)`, ~360pt wide, native look) instead of a plain menu. Sections, top to bottom:
1. **Calendar**: the rest of today's events, plus tomorrow's first event under a small "Tomorrow" label. Show the time range (or "All day") and the title.
2. **Reminders**: incomplete reminders due today or overdue, each with a **checkbox that completes it** in Apple Reminders. Overdue ones get a red due label.
3. **Filed downloads**: files the downloads-organizer filed in the last 24 h, shown as name → folder. Clicking one reveals it in Finder.
4. Bottom: the old menu items as buttons: "New Capture ⌃⌥Space", "Open Ideas Folder", "Open Read Later", "Quit".
Empty sections show one quiet line ("Nothing else today", "No reminders due", "No new downloads"). Data refreshes every time the panel opens and on `EKEventStoreChanged`. If calendar or reminders access is denied, that section shows "Allow access in System Settings → Privacy & Security" with a button that opens that pane.

## Core API, phase 2 (`Sources/QuickCaptureCore/Today.swift`, Foundation only)
```swift
public struct EventItem: Equatable, Sendable {
    public let title: String; public let start: Date; public let end: Date
    public let isAllDay: Bool; public let calendarTitle: String
    public init(title: String, start: Date, end: Date, isAllDay: Bool, calendarTitle: String)
}
public struct ReminderItem: Equatable, Sendable {
    public let id: String; public let title: String; public let due: Date?; public let isCompleted: Bool
    public init(id: String, title: String, due: Date?, isCompleted: Bool)
}
public struct FiledItem: Equatable, Sendable {
    public let name: String      // dest.lastPathComponent
    public let dest: URL
    public let folder: String    // dest's parent path, home shown as "~" (e.g. "~/Downloads/Sorted/Installers")
    public let date: Date        // the run's "started" time
    public init(name: String, dest: URL, folder: String, date: Date)
}
public enum TodayLogic {
    /// today: events with end > now AND start < startOfTomorrow, sorted all-day first, then by start.
    /// tomorrowFirst: among events starting in [startOfTomorrow, startOfDayAfterTomorrow): the earliest
    /// non-all-day event; if there is none, the first all-day one; else nil.
    public static func events(_ all: [EventItem], now: Date, calendar: Calendar = .current) -> (today: [EventItem], tomorrowFirst: EventItem?)
    /// Incomplete reminders with a due date before startOfTomorrow, sorted by due ascending (ties: title).
    public static func reminders(_ all: [ReminderItem], now: Date, calendar: Calendar = .current) -> [ReminderItem]
    /// due < startOfToday(now).
    public static func isOverdue(_ r: ReminderItem, now: Date, calendar: Calendar = .current) -> Bool
}
public enum DownloadsFeed {
    /// <home>/.local/state/downloads-organizer/runs
    public static func defaultRunsDir(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL
    /// Reads every *.json in runsDir (unreadable/invalid files are skipped silently). Skips runs with
    /// "undone": true. Uses moves whose "status" == "done" and whose dest still exists (exists(destPath)).
    /// Keeps items with now - date <= window (and date <= now + 60 s). Newest first; ties by name.
    public static func recent(runsDir: URL, now: Date, window: TimeInterval = 86_400,
                              home: URL = FileManager.default.homeDirectoryForCurrentUser,
                              exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> [FiledItem]
}
```
Run log format (real file, `~/.local/state/downloads-organizer/runs/<run_id>.json`):
```json
{"run_id": "20261214-113116-314962", "started": "2026-12-14T11:31:16.315129-10:00", "undone": false,
 "created_dirs": ["..."], "moves": [{"src": "/Users/.../x.dmg", "dest": "/Users/.../Sorted/Installers/2026-12-14 x.dmg", "status": "done"}]}
```
`started` has 6 fractional digits, which ISO8601DateFormatter rejects. Strip the fraction first (regex `\.\d+`), then parse with a plain `ISO8601DateFormatter()`.

## App, phase 2 (Claude Code)
- EventKit: `requestFullAccessToEvents()` / `requestFullAccessToReminders()`; fetch events from today's start to the end of tomorrow (`predicateForEvents`), and incomplete reminders (`predicateForIncompleteReminders(withDueDateStarting: nil, ending: startOfTomorrow, calendars: nil)`). Map them to the Core structs and filter with TodayLogic. Complete a reminder by its `calendarItemIdentifier`: set `isCompleted = true` and `save(_:commit:)`.
- make_app.sh adds `NSCalendarsFullAccessUsageDescription` and `NSCalendarsUsageDescription`.

## File ownership, phase 2
| Files | Owner |
|---|---|
| `Sources/QuickCaptureCore/Today.swift`, `Tests/QuickCaptureCoreTests/TodayTests.swift`, `Tests/QuickCaptureCoreTests/DownloadsFeedTests.swift` | OpenCode |
| `Sources/QuickCaptureApp/*.swift`, `scripts/make_app.sh` | Claude Code |
| `docs/*`, `Tests/QuickCaptureCoreTests/SmokeTests.swift`, `LeadRegressionTests.swift` | lead |
