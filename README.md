# Quick Capture

A tiny menu bar app for macOS. Press **⌃⌥Space** (Control + Option + Space) anywhere, type one thought, press **Return**.

| You type | It goes to |
|---|---|
| anything with a link (`https://…`, `www.…`) | `~/Notes/read-later.md` and `Read Later.md` in the Obsidian vault |
| starts with `todo` or `-` | Apple Reminders (default list) |
| anything else | a new idea file in `~/Notes/ideas` (Backburner) |

The Idea / Task / Link picker under the box lets you override the choice. Esc closes the box.

## Today view
Click the menu bar icon for a Today panel: the rest of today's calendar plus tomorrow's first event, reminders due today or overdue (tick them off right there), and files the downloads-organizer filed in the last 24 hours (click to reveal in Finder).

## Build & install
```bash
swift test                 # 44 tests, temp folders only
bash scripts/make_app.sh   # builds /Applications/Quick Capture.app
open -a "Quick Capture"
```

Design contract: [docs/DESIGN.md](docs/DESIGN.md). Requires macOS 14+.
