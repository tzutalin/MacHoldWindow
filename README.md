# HoldWindow

Give your app windows a home. HoldWindow is a macOS menu-bar app that creates **holders**: borderless panels with a thin handle bar. Drag any app's window into a holder and the window stays locked to it. Move or resize the holder and the window follows. Pin the holder and its bar floats above other windows. Click the window's green full-screen button and it fills the holder instead of taking over a Space.

Website: https://tzutalin.github.io/MacHoldWindow/ · [Privacy](https://tzutalin.github.io/MacHoldWindow/privacy.html) · [Support / report a bug](https://tzutalin.github.io/MacHoldWindow/support.html)

[![Watch the HoldWindow demo](docs/assets/demo-poster.jpg)](https://tzutalin.github.io/MacHoldWindow/assets/holdwindow-demo.mp4)

**[▶ Watch the demo video](https://tzutalin.github.io/MacHoldWindow/assets/holdwindow-demo.mp4)** (83 s, narrated, recorded in a macOS 26 VM): create a holder, drag TextEdit into it, move it, snap it to the left half and a quarter, pin it so a live view keeps it in sight when Finder covers it, fill the holder with full screen, and let it go.

| Window held in a holder | Menu-bar menu | Hover tips | First-run setup |
|---|---|---|---|
| ![](docs/assets/shot-holding.jpg) | ![](docs/assets/shot-menu.jpg) | ![](docs/assets/shot-tip.jpg) | ![](docs/release-evidence/screenshots/01-setup-guide.png) |

## Features

- **New Holder** from the menu-bar icon, then drag it anywhere by its bar and resize it with the grip at the right end of the bar.
- **Drag to adopt:** drag a window over an empty holder and release; the window snaps into it. You can also use **Adopt Window…** from the menu.
- **Two-way sync:** move or resize the holder or the window and the other follows. Drag the window out of its holder to release it.
- **Pin on top:** a pinned holder's bar floats above other windows. If another window covers the pinned one, HoldWindow shows a live view of it on top (needs the optional Screen Recording permission); click the view or the bar to bring the real window forward. HoldWindow never steals focus on its own.
- **Snap to part of the screen:** the layout button on the bar moves the holder and its window to the left or right half, top or bottom half, a quarter, a third, two thirds, or the whole screen.
- **Arrange holders:** **Arrange Holders…** (in the menu-bar menu and the bar's layout menu) tiles every holder on a display evenly. Pick how many and the shape, drag blocks in the preview to swap who goes where, and HoldWindow moves, adds or closes holders to match.
- **Full screen fits the holder:** the window's full-screen button fills the holder instead.
- Only windows you put in a holder are controlled. HoldWindow collects no data and makes no network requests. The live view of a covered pinned window is only drawn on screen, never saved or sent.

## Install

- **Direct download:** get `HoldWindow-<version>.dmg` from [Releases](https://github.com/tzutalin/MacHoldWindow/releases). It is notarized by Apple. Open it and drag HoldWindow to Applications.
- **Mac App Store:** not available. The App Sandbox blocks the Accessibility calls HoldWindow needs to move other apps' windows, so the notarized DMG is the only release.

On first launch HoldWindow opens a setup window. It needs the **Accessibility** permission to move and resize other apps' windows: System Settings → Privacy & Security → Accessibility → turn on HoldWindow. If HoldWindow is not in the list, click **+** and choose it from Applications.

Requires macOS 14 or later (Apple silicon and Intel).

## Develop

Swift 6, SwiftPM, AppKit. There are no third-party dependencies.

```sh
make help        # all targets
make build       # swift build
make test        # unit tests for HoldWindowCore (Swift Testing)
make dev         # run the debug build with one holder open
make install     # signed release build into /Applications
```

`Sources/HoldWindowCore` is pure, unit-tested logic: holder/window sync, the full-screen gate, the pin guard, drag tracking, snap layouts and geometry. `Sources/HoldWindow` is the AppKit and Accessibility glue. [CLAUDE.md](CLAUDE.md) describes the architecture and its invariants.

## Release

[RELEASE_SOP.md](RELEASE_SOP.md) covers versioning, `make archive`, the notarized DMG (`make dmg`), the App Store upload (`make upload-mas`, blocked for now by the sandbox), testing in the Lume VM, and publishing. Release evidence (screenshots, demo video, test and security reports) is in [docs/release-evidence](docs/release-evidence).

## License

MIT. See [LICENSE](LICENSE).
