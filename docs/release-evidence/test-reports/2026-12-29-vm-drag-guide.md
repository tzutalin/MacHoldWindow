# Drag-in without Accessibility: VM test (2026-12-29)

Build: `scripts/bundle.sh` (Developer ID, not sandboxed), macOS 26 VM `macos-dev`.

| Step | Expected | Observed |
|---|---|---|
| Launch with a stale Accessibility entry (signature changed) | Guide says "Waiting" | Pass |
| Close guide, New Frame, drag Finder by its window edge onto the frame | Guide reopens in front of Finder | Pass (first try it opened behind Finder; fixed with `orderFrontRegardless`). Log: `drop on a frame without Accessibility: showing the setup guide` |
| Click "Open System Settings" | Privacy & Security › Accessibility opens | Pass |
| Remove HoldWindow with −, add it again with + | Guide turns green by itself and comes to the front | Pass |
| Drag Finder onto the frame again | Window adopted and fitted to the frame | Pass. Log: `drop: started=true own=false captured=true moving=true target=true`, `adopted … pid=398` |

Screenshots: `screenshots/vm-drop-without-access-guide.png`, `vm-guide-opens-accessibility.png`, `vm-drop-adopted.png`.
