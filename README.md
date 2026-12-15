# Quick Capture

A tiny menu bar app for macOS. Press **⌃⌥Space** (Control + Option + Space) anywhere, type one thought, press **Return**.

| You type | It goes to |
|---|---|
| anything with a link (`https://…`, `www.…`) | `~/Notes/read-later.md` and `Read Later.md` in the Obsidian vault |
| starts with `todo` or `-` | Apple Reminders (default list) |
| anything else | a new idea file in `~/Notes/ideas` (Backburner) |

The Idea / Task / Link picker under the box lets you override the choice. Esc closes the box.

## Build & install
```bash
swift test                 # 27 tests, temp folders only
bash scripts/make_app.sh   # builds /Applications/Quick Capture.app
open -a "Quick Capture"
```

Design contract: [docs/DESIGN.md](docs/DESIGN.md). Requires macOS 14+.
