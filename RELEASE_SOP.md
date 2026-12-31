# HoldWindow release SOP

A coding agent can follow this end to end. Steps marked **(ask first)** are public or irreversible, so get the user's explicit approval for that release before running them.

## 0. Facts

| | |
|---|---|
| Repo (source + website) | https://github.com/tzutalin/MacHoldWindow, branch `main` (public) |
| Website | https://tzutalin.github.io/MacHoldWindow/ (GitHub Pages from `main:/docs`) |
| Bundle ID | `com.tzutalin.HoldWindow` |
| Team | `L4F845TMUG` (TzuTa Lin) |
| Git identity (repo-level only) | `git config user.name "TzuTa Lin"; git config user.email "tzu.ta.lin@gmail.com"` |
| GitHub auth | `export GH_TOKEN=$(gh auth token --user tzutalin)`. Push over HTTPS with that token (SSH keys on this Mac belong to another account). |
| Notary profile | `holdwindow-notary` in `~/Library/Keychains/login.keychain-db` |
| App Store app password | `APP_PASSWORD` in a git-ignored `secrets.env` (or the environment). Never print or commit it. |
| App Store Connect (ASC) app record | SKU `holdwindow-mac`, primary language English (U.S.), platform macOS. The numeric Apple ID goes in `ASC_APP_ID`. |
| **Release channel** | The notarized Developer ID DMG on GitHub Releases, linked from the website. The Mac App Store is **blocked** (section 7, sandbox check), so sections 10.1–10.3, 10.5 and 10.6 don't run until a sandboxed build passes that check. A DMG can't be uploaded to the App Store. |
| Released | 1.0.0 (build 1), 2026-12-30: https://github.com/tzutalin/MacHoldWindow/releases/tag/v1.0.0 |
| App Store Connect state | App record `ASC_APP_ID` 6854442584. Build 1.0.0 (1) uploaded 2026-12-30, processed, attached to the 1.0.0 version page and given to the internal TestFlight group "Internal". Version page, App Information, age rating (4+), content rights, App Privacy (Data Not Collected, published), price (Free) and availability (174 regions, no China mainland) are filled in. **Not submitted.** Build 1 is used up, so the next upload needs build 2. Submit only after the TestFlight sandbox check (section 7) passes and the user says "yes, submit" (10.6). |

Environment variables (names only; values never go in the repo, logs or reports):

| Name | Used by | Meaning |
|---|---|---|
| `APP_PASSWORD` | `upload-mas.sh`, `altool`, `notarytool store-credentials` | App-specific password for the Apple ID |
| `APPLE_ID` | `upload-mas.sh` | Apple ID e-mail (default `tzu.ta.lin@gmail.com`) |
| `ASC_APP_ID` | `upload-mas.sh` | Numeric Apple ID of the ASC app record |
| `SIGN_IDENTITY` | `bundle.sh` | Local dev signing identity (default `Apple Development`) |
| `DEVID_SHA1` | `dmg.sh` | SHA-1 of the Developer ID Application identity, if auto-detect is ambiguous |
| `NOTARY_PROFILE`, `NOTARY_KEYCHAIN` | `dmg.sh` | Notary keychain profile (default `holdwindow-notary`) and keychain path |
| `GH_TOKEN` | `gh` | GitHub token from `gh auth token --user tzutalin` |
| `CUA_SESSION` | `vm_cua.sh` | Your own cua session label (section 13) |

If `APP_PASSWORD` is not in the shell, source a secrets file without echoing it: `set -a; . <path>/secrets.env; set +a`. Report only exit codes and status lines.

## 1. Prerequisites

- Xcode with the Apple account signed in (Settings › Accounts); certificates `Developer ID Application`, `Apple Distribution` and `3rd Party Mac Developer Installer` for team L4F845TMUG. Check with `security find-identity -v -p codesigning`.
- `brew install xcodegen gitleaks`; `gh`; `lume` with the VM `macos-dev`.
- Notary credentials, one-time:
  `xcrun notarytool store-credentials holdwindow-notary --apple-id tzu.ta.lin@gmail.com --team-id L4F845TMUG --password "$APP_PASSWORD" --keychain ~/Library/Keychains/login.keychain-db`
  Always pass `--keychain`; without it, lookups from non-interactive shells fail with "No Keychain password item found".

## 2. Branch and tree

```sh
git status                     # clean
git switch main && git pull
git config user.email          # tzu.ta.lin@gmail.com
```

## 3. Quality checks

```sh
make test                      # all Swift Testing tests pass
make lint                      # advisory; don't introduce new warnings in files you touched
gitleaks git --no-banner .     # no leaks
```

Do this before upload: one upload per build number, and a build number can never be reused (section 6).

## 4. Security and compliance

- `make check-private-api` must print `private API check: clean`. App Review rejects private APIs (2.5.1), and the rejection only arrives days after upload.
- No update checks, no "download" links in the app (2.4.5). Links go only to the website, privacy and support pages (`Sources/HoldWindow/Links.swift`).
- Window titles are only logged with `privacy: .private`.
- Re-run the app-store-compliance and security-audit skills (`.claude/skills/`) for any release that changes permissions, entitlements, networking or data handling. Save the report to `docs/release-evidence/security-reports/<date>-v<version>-*.md`.

## 5. Tests

- Unit: `make test`.
- End-to-end GUI: in the Lume VM (section 13). A host run (section 13.1) only happens when the user asks for one, and it comes on top of the VM run, never instead of it. Cover: first-run guide → grant → green; New Holder; drag-adopt a TextEdit window; move and resize the holder (the window follows); pin; a snap layout; full screen fills the holder; Arrange Holders… (count up and down, shape, swap, Cancel, a pinned holder, a refusing app); drag out to release; Help links open the website; Quit.
- Save the test report to `docs/release-evidence/test-reports/<date>-v<version>-e2e.md`.

## 6. Version (SemVer)

`MAJOR.MINOR.PATCH`: patch for fixes, minor for features, major for breaking behavior. Set the **same** values in:

- `Resources/Info.plist`: `CFBundleShortVersionString` (version) and `CFBundleVersion` (build).
- `packaging/project.yml`: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`.

The build number goes up by one for **every** App Store upload, even a failed one. Never reuse a version or build number that was published or uploaded. Write release notes (What's New) for every locale in `packaging/app-store/metadata.md`.

## 7. Build and package

```sh
make archive    # build/export-mas/HoldWindow.pkg (sandboxed) + build/export-devid/HoldWindow.app
make dmg        # re-sign unsandboxed, notarize, staple → dist/HoldWindow-<version>.dmg + .sha256
```

**Why the DMG is unsandboxed:** a sandboxed app that calls `AXIsProcessTrustedWithOptions(prompt)` is never added to System Settings › Accessibility (seen on macOS 26.6). The setup guide could not work. `dmg.sh` re-signs a copy with no entitlements (hardened runtime, timestamp), then fails if `app-sandbox` is still present. The App Store build must stay sandboxed.

### Sandbox check (before each App Store submission)

In the VM, deploy the **sandboxed** app (`build/HoldWindow.xcarchive/Products/Applications/HoldWindow.app`, or the MAS-signed app re-signed with Developer ID plus the same entitlements). Add it with **+** in Accessibility, then confirm a holder can adopt and move a TextEdit window. If AX calls fail under the sandbox, do **not** submit; report it as a blocker.

**Result for 1.0.0 (build 1), 2026-12-29, macOS 26 VM: BLOCKER, do not submit.**

- After removing the old entry with **−** and adding the sandboxed app with **+**, the guide turns green (`AXIsProcessTrusted` is true).
- Every AX call to another app still fails. Adopt Window… shows "No windows" and drag-to-adopt logs `captured=false`. The kernel logs `Sandbox: HoldWindow(<pid>) deny(1) mach-lookup com.apple.axserver (per-pid)`.
- Adding `com.apple.security.temporary-exception.mach-lookup.global-name = [com.apple.axserver]` does not change it: still denied.
- The pin mirror was not reached, because nothing can be adopted.

The App Sandbox blocks an app that controls other apps' windows. Until a sandbox-compatible path is proven in the VM, distribute the Developer ID DMG only; an upload to App Store Connect would only deliver a build that can't work.

## 8. Signing and notarization checks

```sh
pkgutil --check-signature build/export-mas/HoldWindow.pkg | head -3   # 3rd Party Mac Developer Installer
xcrun stapler validate dist/HoldWindow-<version>.dmg
spctl -a -t open --context context:primary-signature -vv dist/HoldWindow-<version>.dmg   # Notarized Developer ID
```

## 9. Commit and push

Review `git diff`. Run `gitleaks dir` on anything new. Commit as TzuTa Lin.

```sh
TOKEN=$(gh auth token --user tzutalin)
git -c credential.helper= -c "credential.helper=!f(){ echo username=tzutalin; echo password=$TOKEN; };f" \
  push https://github.com/tzutalin/MacHoldWindow.git main
```

## 10. Publish

Uploaded, submitted and published are three different states. Report only the one you verified.

**Current path (DMG only):** sections 7 → 8 → 9 → 10.4 → 11. Sections 10.1–10.3, 10.5 and 10.6 are App Store steps. They stay here for when the sandbox blocker is solved; skip them until then and never claim an App Store release.

### 10.1 App Store Connect app record (one time) — blocked, see section 7

An upload needs an app record. Check whether it exists, using the same credentials as the upload:

```sh
set -a; . <path>/secrets.env; set +a
xcrun altool --list-apps -t macos -u "${APPLE_ID:-tzu.ta.lin@gmail.com}" -p @env:APP_PASSWORD | grep -i -B3 -A3 com.tzutalin.HoldWindow
```

If the bundle id is listed, note its `ID`; that is `ASC_APP_ID`. If nothing matches, a human must create the record in the browser. `altool` can't create apps, and no ASC API key is configured. Don't automate the browser for this unless the user asks; once the record exists, the user may ask an agent to fill in the other ASC pages through their logged-in browser (done for 1.0.0 with ego-browser).

1. Make sure the bundle id exists: developer.apple.com › Certificates, IDs & Profiles › Identifiers (Xcode usually registers it during `make archive` with `-allowProvisioningUpdates`).
2. https://appstoreconnect.apple.com › Apps › **+** › **New App**:
   - Platforms: **macOS**
   - Name: `HoldWindow`
   - Primary language: **English (U.S.)**
   - Bundle ID: `com.tzutalin.HoldWindow`
   - SKU: `holdwindow-mac`
   - User access: Full Access
3. Open the app › App Information. Copy the numeric **Apple ID** (shown as "Apple ID" in the General Information box). That is `ASC_APP_ID`.

### 10.2 Upload the build — blocked, see section 7

```sh
make test && make archive                 # build/export-mas/HoldWindow.pkg, private-API check runs inside
scripts/check-private-api.sh build/HoldWindow.xcarchive/Products/Applications/HoldWindow.app
set -a; . <path>/secrets.env; set +a
export ASC_APP_ID=<numeric Apple ID>
make upload-mas                           # runs altool --upload-package
```

`ASC_APP_ID` and `APP_PASSWORD` must be set. Success ends with `uploaded <version> (<build>)` and altool reports no errors. A failure such as `DUPLICATE` or "bundle version already used" means raise the build number (section 6) and archive again.

**Verify:** Apple processes the build in 10 to 30 minutes and e-mails the result. Then check ASC › the app › **TestFlight** › macOS builds: the build shows *Processing*, then it is usable. Invalid-binary e-mails arrive here too. Don't treat the upload as done until the build appears.

Also run `make dmg` to refresh `dist/HoldWindow-<version>.dmg` (notarize and staple). It uses the keychain profile from section 1.

### 10.3 TestFlight (sandbox check) — run this before 10.6

TestFlight for macOS: ASC › TestFlight. Add yourself as an internal tester (no review needed for internal testing). Install from the TestFlight app on a Mac and run the sandbox check in section 7. Export compliance: the app uses no non-exempt encryption (`ITSAppUsesNonExemptEncryption` is false in Info.plist), so answer that prompt accordingly if it appears.

### 10.4 GitHub release and website **(ask first)**

1. `git tag v<version>`, then push the tag as in section 9.
   `gh release create v<version> dist/HoldWindow-<version>.dmg dist/HoldWindow-<version>.dmg.sha256 -R tzutalin/MacHoldWindow --title "HoldWindow <version>" --notes-file <notes>`
2. Pushing `main` redeploys Pages. Then run `make site-check`.

### 10.5 Fill in the version page — blocked

In ASC › Distribution › macOS › the version (create `<version>` with **+** if needed), fill in every locale from `packaging/app-store/metadata.md` (the source of truth; the table below is a summary):

| Locale | Subtitle | Keywords | What's New (1.0.0) |
|---|---|---|---|
| en-US (primary) | Pin & hold any app window | window,manager,always on top,float,pin,snap,resize,layout,organizer,tile,picture,overlay,menu bar | First release. Create holders, drag any app's window in, pin it on top, move and resize it together, and make full screen fill the holder. Arrange Holders tiles them evenly across a display, as one or many. |
| zh-Hant | 視窗釘選置頂與框架管理 | 視窗,管理,置頂,釘選,浮動,分割,調整大小,排列,選單列,效率,多工,畫面 | 首次發佈。建立框架、拖入任何 App 的視窗、釘選置頂、一起移動與調整大小，全螢幕會填滿框架；「Arrange Holders」可把框架平均排滿螢幕。 |
| zh-Hans | 窗口置顶固定与框架管理 | 窗口,管理,置顶,固定,悬浮,分屏,调整大小,排列,菜单栏,效率,多任务,工具 | 首次发布。创建框架、拖入任何应用的窗口、置顶固定、一起移动和调整大小，全屏会填满框架；“Arrange Holders”可把框架平均铺满屏幕。 |
| ja | ウインドウを固定・最前面に | ウィンドウ,管理,最前面,固定,フロート,リサイズ,配置,整理,メニューバー | 初回リリース。フレームを作成し、任意のアプリのウインドウを入れて最前面に固定、一緒に移動・リサイズでき、フルスクリーンはフレームに収まります。「Arrange Holders」でフレームを画面に均等配置できます。 |

Name is `HoldWindow` in every locale. Also paste each locale's Promotional text and Description from `metadata.md`. Limits: name and subtitle 30 characters, keywords 100 bytes (comma-separated, no spaces after commas, no words already in the name or subtitle), promotional text 170.

Fixed fields:

- Category: Productivity (primary), Utilities (secondary). Price: Free. Age rating: 4+. Copyright `2026 TzuTa Lin`.
- Support URL `https://tzutalin.github.io/MacHoldWindow/support.html`, Marketing URL `https://tzutalin.github.io/MacHoldWindow/`, Privacy Policy URL `https://tzutalin.github.io/MacHoldWindow/privacy.html`.
- App Privacy: **Data Not Collected**.
- Availability: all countries except China mainland (section 12).

**Screenshots (macOS):** 1 to 10 per locale, PNG or JPEG, no alpha, 16:10 only. Accepted sizes: **2880×1800**, **2560×1600**, **1440×900**, **1280×800**. Use 2880×1800 as the master set and keep the same set for every locale unless the UI is localized. Put them in `packaging/app-store/screenshots/`, built from `docs/release-evidence/screenshots/` (section 14). Show: a holder with a window in it, pin on top, a snap layout, the Arrange Holders overview, the setup guide. Check for personal data before upload.

Then:

- Build: **Add Build** and pick the processed build.
- App Review Information: paste `packaging/app-store/review-notes.md` into Notes; sign-in not required; contact TzuTa Lin, tzu.ta.lin@gmail.com, with a phone number.
- Save. Do not press anything else.

### 10.6 Submit for Review **(manual approval gate)** — blocked

Stop here and ask the user. Show them: version, build number, the unverified items in section 7, and the screenshots. Submit only after an explicit "yes, submit" for this version. An agent must never submit on its own, and never creates a public release as part of an upload.

After approval: **Add for Review**, then **Submit for Review**. Track the status: *Waiting for Review*, *In Review*, *Ready for Distribution*. Never call the app published before ASC shows **Ready for Distribution** and the App Store page loads.

## 11. Post-release checks

- `curl -sIL https://github.com/tzutalin/MacHoldWindow/releases/download/v<version>/HoldWindow-<version>.dmg` ends with 200, and the sha256 matches.
- `make site-check` reports 200 for /, /privacy.html and /support.html.
- In the VM, install from the downloaded DMG: Gatekeeper opens it without a warning, and the guide shows.
- On request, the same install on the host (section 13.1).

## 12. Rollback and incidents

- **Bad DMG:** delete the release asset (`gh release delete-asset`), mark the release as pre-release or delete it, then ship a patch with a **new** version. Never re-upload with the same version.
- **App Store:** before approval, use *Remove from Review* in ASC. After release, remove the version from sale under Pricing and Availability, or ship a patch. Expedited review is available for critical bugs.
- **Rejected:** read App Review › Messages, fix it, upload a new build number, then attach the new build and resubmit. If the status is stuck at *Waiting for Review*, the Messages tab may hide an automated rejection.
- **China mainland:** if submission is blocked by filing requirements, remove China mainland from Availability.

## 13. Testing the macOS app in the Lume VM (sandbox)

All macOS application GUI testing happens inside the Lume VM, not on the host Mac. The only exception is a host run the user asks for (section 13.1).

Environment

- Lume VM: macos-dev
- VM user: lume
- Installation directory: ~/Applications/
- CUA MCP target: cua-driver-vm (the in-VM cua-driver, driven through `vm_cua.sh`)
- Host CUA target: cua-driver. Never use it for app testing.

Workflow

1. **Build:** Inspect the project and use its existing Xcode project/workspace and scheme to build the macOS application on the host Mac. Build for the VM's architecture. For HoldWindow: `make archive`. That gives a universal build; the DMG app is `build/dmg-app/HoldWindow.app`.
2. **Locate the app:** Identify the generated .app bundle from the build output. Do not assume the app name or build path; inspect the actual build products.
3. **Connect to Lume:** Verify that macos-dev is running and retrieve its IP dynamically:
   `VM_IP=$(lume get macos-dev --format json | jq -r '.[0].ipAddress')`
4. **Deploy:** Package the .app bundle with ditto, transfer it into the VM using scp, and extract it under ~/Applications/. Preserve macOS bundle metadata, resources, and permissions. Replace the previous version safely.
5. **Launch:** Use SSH to execute `open ~/Applications/<AppName>.app` inside the VM. If an older instance is running, terminate that application instance before relaunching.
6. **Test:** Use cua-driver-vm exclusively to interact with the application. Verify startup, navigation, buttons, user workflows, keyboard input, window resizing, and visual layout. Capture screenshots when useful.

Helper scripts (lume-vm-app-test skill, `~/.claude/skills/lume-vm-app-test/scripts/`):
- `vm_preflight.sh`
- `vm_deploy_app.sh <app>` does steps 3–4.
- `vm_ssh.sh '<cmd>'`
- `vm_cua.sh <tool> '<json>'`: act with `element_token "<snapshot_id>:N"`. Use `-o file.png` for screenshots, and `start_recording` with `record_video:true` for the demo MP4.

HoldWindow specifics:
- The Accessibility grant in the VM needs the VM user's password typed into a secure dialog. cua cannot type it, so a human must, through `lume attach macos-dev`. The grant follows the signing identity, so it survives redeploys of the same Developer ID build.
- Never run GUI automation against the host desktop (CLAUDE.md working rules), except for a host run the user asked for (section 13.1).
- Check first that no other session is using the VM (for example recording a demo). Don't touch a VM someone else is driving.

VM tips:

- The VNC pointer resets on each `vncdo` call, so always `move` before `click`.
- `vncdo drag` hangs. Use `mousedown`, `move`, `mouseup` instead.
- `osascript` over ssh hangs on an Automation prompt. Don't use it.
- Use your own cua session label (`export CUA_SESSION=<unique label>` or `vm_cua.sh -s <label>`). Another session may end the default one.
- Sandboxed builds aren't added to Accessibility automatically. Open System Settings › Privacy & Security › Accessibility and add the app with **+**.
- Screen Recording (for the pin mirror) only takes effect after **Quit & Reopen**.
- On macOS 26 the first live mirror shows a system prompt: "HoldWindow is requesting to bypass the system private window picker". This is the OS's standard prompt for apps that use ScreenCaptureKit directly. Click **Allow**. It is expected, not a defect.
- To test Gatekeeper the way a downloader sees it, keep the quarantine flag on the copied DMG (`xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" <dmg>`). The app then runs App-Translocated on first launch, which is normal.
- A hovered green button opens the tiling popover. To test native full screen, use Ctrl-Cmd-F or **Full Screen › Entire Screen**.
- The VM may have no outbound network (`curl` returns 000). For Help links, check that Safari opens the right URL in its address bar, and check the page itself from the host.
- Deploy with `~/.claude/skills/lume-vm-app-test/scripts/vm_deploy_app.sh <path to .app>`; the app lands in `~/Applications/` as user `lume`.

### 13.1 Host E2E (only when the user asks)

The VM stays the default. When the user explicitly asks for a run on their own Mac, it is allowed with these limits:

- Ask before you quit the user's running HoldWindow; their holders go away. Relaunch HoldWindow when you're done.
- Install the downloaded release DMG, not a local build. Check the sha256 and `spctl` first (section 11). If `open` makes macOS show a Gatekeeper or permission prompt, the user clicks it.
- Test only with windows the run opened itself (a TextEdit document in a temp folder) on the main display. Don't touch the user's other windows, apps or displays.
- Act through accessibility actions by label (status menu, bar buttons, menu items). No synthetic drags. Drag-adopt, move and resize stay VM-only.
- Read-only checks (`CGWindowListCopyWindowInfo`, `/usr/bin/log show`, `screencapture -l <windowID>` of your own windows) are fine. Crop screenshots to the windows you opened before saving them as evidence.
- Save the report as `docs/release-evidence/test-reports/<date>-v<version>-host-e2e.md`.

Host notes:

- On macOS 26, Control Center draws the menu-bar extras, so the HoldWindow icon has no window of its own in `CGWindowList`. If the menu bar is full, macOS hides the newest icon behind the notch with no message. HoldWindow then looks like it isn't running. To find it, make room (quit another menu-bar app, or ⌘-drag icons out) or check System Settings › Menu Bar.
- A downloaded app copied with `ditto` keeps its quarantine flag and runs App-Translocated (from `/private/var/folders/.../AppTranslocation/...`) until it is moved in Finder or opened from Finder once. That's normal.
- The shell that runs the agent usually has no Accessibility grant, so an AX helper compiled in the shell fails as "not trusted". Use the cua driver, which has its own grant.

## 14. Release evidence

Under `docs/release-evidence/` (published with the site, so only public-safe content):
- `screenshots/`: numbered workflow shots. These also feed the website and the App Store screenshots: 16:10 only: 2880×1800, 2560×1600, 1440×900 or 1280×800, in `packaging/app-store/screenshots/` (section 10.5).
- `videos/holdwindow-demo.mp4`: the E2E walkthrough, embedded on the landing page.
- `test-reports/`, `security-reports/`.

Check that no shot shows passwords, tokens, email contents or personal data.

## 15. Documentation

Update `README.md`, `CLAUDE.md` (AGENTS.md is a symlink to it), this SOP and `packaging/app-store/*.md` whenever the release process or behavior changes.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `No Keychain password item found for profile` | Add `--keychain ~/Library/Keychains/login.keychain-db`, or store the profile again (section 1) |
| `codesign: ambiguous` for Developer ID | The identity is in the keychain twice. `dmg.sh` signs by SHA-1, or set `DEVID_SHA1` |
| HoldWindow is running but has no menu-bar icon | The menu bar is full and the icon is behind the notch (section 13.1). Make room or check System Settings › Menu Bar |
| HoldWindow missing from the Accessibility list | It's a sandboxed build. Add it with +, or use the DMG build |
| The grant stops working after a rebuild | Remove HoldWindow with − in Accessibility and add it again with + (the signature changed; off/on is not enough across certificates) |
| altool `DUPLICATE` / bundle version used | Raise `CFBundleVersion` / `CURRENT_PROJECT_VERSION` |
| Export can't find a profile | `archive.sh` uses `-allowProvisioningUpdates`; Xcode must be signed in |
