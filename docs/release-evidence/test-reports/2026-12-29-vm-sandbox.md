# Sandboxed (App Store) build in the Lume VM, 2026-12-29

Build: `build/HoldWindow.xcarchive/Products/Applications/HoldWindow.app`, 1.0.0 (1), Apple Development signed, `com.apple.security.app-sandbox` = true. VM `macos-dev`, macOS 26.

| Step | Expected | Observed |
|---|---|---|
| Launch with a stale Accessibility entry (old signature) | Guide says waiting | Guide says waiting although the switch is on |
| Switch HoldWindow off and on | Guide turns green | Still waiting |
| Remove with −, add `~/Applications/HoldWindow.app` with + | Guide turns green | Green: "Accessibility is on. HoldWindow is ready." |
| New Frame | Empty frame | OK |
| Drag TextEdit by its title bar onto the frame | Window adopted | Not adopted. `drop: started=true own=false captured=false` |
| Adopt Window… submenu | Lists TextEdit and Finder windows | "No windows" |
| Kernel log | none | `Sandbox: HoldWindow deny(1) mach-lookup com.apple.axserver (per-pid)` |
| Re-sign with temporary-exception mach-lookup `com.apple.axserver` | AX works | Same denial, "No windows" |

Also found and fixed in this run: a drag that started on another app's title bar lying over a HoldWindow frame or the setup guide was treated as HoldWindow's own gesture (`own=true`), so the window could not be dropped in. `DragDetector` now checks the topmost window at the click point (`NSWindow.windowNumber(at:belowWindowWithWindowNumber:)`). After the fix the same drag logs `own=false`.

Verdict: the sandboxed build cannot control other apps' windows. Do not submit it for review.
