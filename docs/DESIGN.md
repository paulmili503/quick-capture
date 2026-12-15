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
