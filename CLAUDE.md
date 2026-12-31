# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

HoldWindow is a macOS menu-bar app (`LSUIElement`, no Dock icon). Its frames are borderless panels: a 28pt handle bar plus an empty "body". When a frame hosts another app's real window, it steers that window through the Accessibility (AX) API so the window stays the same size and position as the frame. Users can:
- pin a frame on top
- drag a frame around
- drop windows onto empty frames to adopt them

Native full screen is turned into "fill the frame". Swift 6 / SwiftPM, AppKit, macOS 14+. Bundle id `com.tzutalin.HoldWindow`.

There are two release builds. The Mac App Store build is sandboxed (`packaging/HoldWindow.entitlements`). The Developer ID DMG and the local `bundle.sh` build are not. A sandboxed app is never added to the Accessibility list when it asks, so a sandboxed user has to add it with "+". `RELEASE_SOP.md` has the details.

The public repo is github.com/tzutalin/MacHoldWindow. `docs/` is its GitHub Pages site (landing, privacy, support) at https://tzutalin.github.io/MacHoldWindow/, and `Sources/HoldWindow/Links.swift` points at it from the Help menu.

## Commands

```sh
swift build                                   # debug build
swift test                                    # Core unit tests (Swift Testing)
swift test --filter SyncEngineTests           # one file's tests (tests are free @Test functions, no suites)
swift test --filter echoIgnored               # one test by function name
scripts/bundle.sh                             # release build → signed build/HoldWindow.app
scripts/install.sh                            # bundle, copy to /Applications, relaunch
scripts/make-icon.sh                          # regenerate Resources/AppIcon.icns from scripts/make-icon.swift
make help                                     # every target (build/test/lint/archive/dmg/upload-mas/site-check…)
scripts/archive.sh                            # Xcode archive (xcodegen from packaging/project.yml) → MAS pkg + Developer ID app
scripts/dmg.sh                                # unsandboxed re-sign, notarize, staple → dist/HoldWindow-<version>.dmg
scripts/check-private-api.sh <app>            # App Review 2.5.1 guard: no private AX/CGS/SLS symbols
.build/debug/HoldWindow --new-frame           # DEBUG-only test hook: open a frame at launch (repeatable)
.build/debug/HoldWindow --setup-guide         # DEBUG-only: open the permission setup guide even if trusted
.build/debug/HoldWindow --render-guide /tmp/out  # DEBUG-only: write guide-waiting.png / guide-ready.png and quit
/usr/bin/log stream --predicate 'subsystem == "com.tzutalin.HoldWindow"' --level info
```

Call `/usr/bin/log` by its full path. The shell's command rewriting garbles plain `log stream` output.

The launch hooks and the Debug menu are compiled only in DEBUG builds (`#if DEBUG`), so release builds don't have them. Window titles are logged with `privacy: .private`. Version and build number live in both `Resources/Info.plist` and `packaging/project.yml`; bump them together, following `RELEASE_SOP.md`.

## Signing and the Accessibility permission

The Accessibility (TCC) grant is tied to the code signature. `bundle.sh` signs with `SIGN_IDENTITY`, which defaults to `"Apple Development"`. Keep that identity stable, or every rebuild loses the grant. If the grant stops working after a rebuild (the guide says "Waiting" although the switch is on), remove HoldWindow with "−" in System Settings → Privacy & Security → Accessibility and add it again with "+". Switching it off and on is not enough when the signing certificate changed (Apple Development ↔ Developer ID). Nothing that moves windows works without the grant.

If HoldWindow is missing from the list, or a hand-added row stays "Waiting":
1. Delete any other `HoldWindow.app` copies with the same bundle id (`build/`, `dist/dmg-staging`, DerivedData). Unregister them with `lsregister -u <path>`, so that only `/Applications/HoldWindow.app` remains.
2. Run `tccutil reset Accessibility com.tzutalin.HoldWindow` and relaunch the app.
3. macOS shows its own "would like to control this computer" prompt. Click **Open System Settings** in that prompt.
4. If the list still looks stale, quit and reopen System Settings. The row then appears, already switched on.

## Architecture

There are two targets, split by testability:

- **`HoldWindowCore`** is pure logic with no AppKit or AX, and it is fully unit-tested. Each type is a small state machine. The app layer feeds it observations and carries out the commands it returns:
  - `SyncEngine` is the two-way sync between frame and window. It returns `setWindow` / `setContent` / `release`. It suppresses echoes of our own `setFrame` (within a tolerance) and distinguishes a user gesture from an app-driven change. When a user drag is dropped outside the frame, it releases the window. When the read-back frame differs from what was requested (an app refused a size), `windowAccepted(actual:)` adapts the frame to it and remembers a larger-than-asked size as the window's `minimumSize`.
  - `FullScreenGate`: entering full screen triggers `exitFullScreen`, and the exit is followed by `refitAfterExit`.
  - `PinGuard` keeps a pinned frame's window in view. Each tick it gets whether the window is covered; it tries an AX raise (throttled, deferred while the mouse is down), and after `maxAttempts` failed raises asks for a live mirror, hidden again once uncovered. macOS 26 ignores AX raises from a background app while another app is active, so the mirror is what actually works.
  - `SnapLayout`: preset content rects (halves, quarters, thirds, two thirds, fill) for a screen's visible frame, leaving room for the bar.
  - `Arrangement`: Arrange Holders math. Even blocks for a display (grid, columns, rows; outer edges exact, shapes under 160×120 content not offered), the reading order (unpinned hosted, pinned hosted, empty) and an `ArrangePlan` of moves, closes and creates. `plan(…minimums:)` widens a row's or column's blocks for windows with a known minimum size (`distribute`, water-filling) so a window that refuses to shrink doesn't overlap its neighbour; the app arranges once, then once more if a window refused its block for the first time. `reconcile` keeps the overview's order when holders come and go.
  - `WindowDragTracker` detects a foreign window being dragged and finds the drop target.
  - `Geometry`: AppKit↔AX coordinate flip (`Coordinates`) and the bar/body layout (`FrameLayout`).
- **`HoldWindow`** (the executable) is the AppKit/AX glue. It is checked by hand, not by unit tests.
  - `AX/`: `AXWindow` wraps `AXUIElement`. `AXWindowObserver` delivers AX notifications on the main run loop. `WindowCatalog` lists and finds windows and checks on-screen state via `CGWindowList`. `WindowRaiser` raises a window without activating its app.
  - `Frame/`: `FrameController` owns one frame's `HandleBarPanel` and `BodyPanel`, plus an optional `HostedWindow` and a `WindowMirror` (ScreenCaptureKit live view of a covered pinned window, shown only with the optional Screen Recording grant; `PermissionGate` offers that grant in the guide). `HostedWindow` binds one AX window to its frame and runs SyncEngine and FullScreenGate against it.
  - `MouseMonitor` is a single combined global and local left-mouse monitor. Handlers run in subscription order. `DragDetector` uses it for drag-to-adopt, `HostedWindow` uses it for gesture detection.
  - `AppController` owns the status-item menu (New Holder, Arrange Holders…, Adopt Window…, Debug in DEBUG builds, Permissions Guide…, Help links) and the frames list in back-to-front order. Arrange Holders… opens `Arrange/ArrangeOverviewWindow` and applies an `ArrangePlan` from Core `Arrangement` (close, then move, then create). The UI calls frames "holders"; code identifiers still say frame. It also runs the 0.25s pin timer (`enforcePins`: `WindowCatalog.windowsAbove` → `PinGuard`) and Space/hide visibility. `PermissionGate` shows the setup guide until the Accessibility grant exists. Opening the app again while it runs (`applicationShouldHandleReopen`) pops the status menu up at the pointer, for users whose menu-bar icon is hidden.

### Invariants that span files

- **Coordinates:** every rect in Core and in the app layer uses AppKit global coordinates (bottom-left origin). Conversion to AX coordinates (top-left origin, based on `NSScreen.screens[0]`) happens **only** inside `AXWindow`.
- **`setContent(_:notify:)`:** use `notify: true` when the user changed our chrome, which pushes the change to the window through `HostedWindow.frameDidChange`, coalesced to one update per 1/60s. Use `notify: false` when the window drove the change. Mixing these up causes feedback loops.
- **Moving a window between frames:** the source frame must release on mouse-up before the target adopts. `DragDetector` therefore defers its adopt by one main-queue turn. It never adopts a window that some frame still hosts (`isSameWindow`), and it ignores gestures that start on our own panels.
- **Focus:** never call `NSRunningApplication.activate` except when the user clicks a frame's bar or its mirror, or to hand focus back to the app the user was in when our own setup guide or Arrange overview closes (and only while we are still the active app). Re-raise goes through `WindowRaiser` (AX raise only).
- **Panel behaviour:** our panels are nonactivating and the app is almost never active. Hence `orderFrontRegardless()`, `acceptsFirstMouse`, manual bar dragging, and `HoverTip` instead of AppKit tooltips (those only show in the active app).
- **Right to left:** `isRightToLeft` comes from the localization in use, not `NSApp.userInterfaceLayoutDirection` (AppKit reports left to right when only the app's language is Arabic/Hebrew/Urdu). Windows call `applyLayoutDirection` on their content; margins go on a container, not `NSStackView.edgeInsets`, which land on the wrong side when mirrored. Our windows that must stay above pinned holders (`.floating`) use `.modalPanel`.
- **Hidden windows:** while the hosted window is hidden, minimized, or on another Space, the chrome is hidden and snap-back is skipped (`HostedWindow.isChromeHidden`).
- **Refused sizes:** `AXWindow.setFrame` tolerates a refused size and throws only when the position can't be set. Callers read the frame back and adapt.

## Working rules

- Don't post synthetic mouse or keyboard events (cua drag/click, CGEvent tools) on the user's live desktop. It has hit other apps before. GUI behaviour is verified by the user from the manual checklist. Read-only inspection, such as `CGWindowListCopyWindowInfo` and `screencapture -l <windowID>`, is fine.
- New logic belongs in `HoldWindowCore`, test-first, so the app layer stays thin glue.
- Only public Apple APIs. `_AXUIElementGetWindow` and other private calls fail App Review, and `check-private-api.sh` enforces that. No update checks or download links inside the app (App Review 2.4.5).
- GUI testing of release builds happens in the Lume VM `macos-dev` (see `RELEASE_SOP.md`). A host run happens only when the user asks for one, under the limits in `RELEASE_SOP.md` section 13.1.
- Release evidence (screenshots, video, test and security reports) lives in `docs/release-evidence/`. Vendored agent skills live in `.claude/skills/` (`.agents/skills` links to it; sources are in `SOURCES.md`). `AGENTS.md` is a symlink to this file.
- Design docs live in `docs/superpowers/` and are kept local (git-ignored):
  - the spec: `specs/2026-12-28-window-frame-design.md`
  - the plan: `plans/2026-12-28-window-frame.md`
  - the manual test matrix: `notes/manual-test-matrix.md`
  - the raise spike: `notes/raise-spike.md`
