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

## 4. Security and compliance

- `make check-private-api` must print `private API check: clean`. App Review rejects private APIs (2.5.1), and the rejection only arrives days after upload.
- No update checks, no "download" links in the app (2.4.5). Links go only to the website, privacy and support pages (`Sources/HoldWindow/Links.swift`).
- Window titles are only logged with `privacy: .private`.
- Re-run the app-store-compliance and security-audit skills (`.claude/skills/`) for any release that changes permissions, entitlements, networking or data handling. Save the report to `docs/release-evidence/security-reports/<date>-v<version>-*.md`.

## 5. Tests

- Unit: `make test`.
- End-to-end GUI: in the Lume VM only (section 13). Cover: first-run guide → grant → green; New Frame; drag-adopt a TextEdit window; move and resize the frame (the window follows); pin; full screen fills the frame; drag out to release; Help links open the website; Quit.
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

In the VM, deploy the **sandboxed** app (`build/HoldWindow.xcarchive/Products/Applications/HoldWindow.app`, or the MAS-signed app re-signed with Developer ID plus the same entitlements). Add it with **+** in Accessibility, then confirm a frame can adopt and move a TextEdit window. If AX calls fail under the sandbox, do **not** submit; report it as a blocker.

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

1. **GitHub release (ask first):**
   `git tag v<version> && <push the tag as above>`
   `gh release create v<version> dist/HoldWindow-<version>.dmg dist/HoldWindow-<version>.dmg.sha256 -R tzutalin/MacHoldWindow --title "HoldWindow <version>" --notes-file <notes>`
2. **Website:** pushing `main` redeploys Pages. Then run `make site-check`.
3. **App Store upload (ask first):** `make upload-mas` (needs `ASC_APP_ID` = the app's numeric Apple ID and `APP_PASSWORD`). An upload only delivers the build. Apple processes it in 10–30 minutes and sends an email.
4. **App Store Connect** (browser, ego-browser):
   - Distribution › macOS › the version (create `<version>` with + if needed).
   - For **every** locale: What's New, Keywords, Promotional text and Description from `packaging/app-store/metadata.md`.
   - App Information: Subtitle (localized), Privacy Policy URL, category.
   - Add Build.
   - App Review Information: paste the notes from `packaging/app-store/review-notes.md`; sign-in not required; contact info.
   - Save.
5. **Submit for Review (ask first).** Then track the status: *Waiting for Review* → *In Review* → *Ready for Distribution*. Never call it published before ASC shows **Ready for Distribution** and the App Store page loads.

Uploaded, submitted and published are three different states; report the one that was verified.

## 11. Post-release checks

- `curl -sIL https://github.com/tzutalin/MacHoldWindow/releases/download/v<version>/HoldWindow-<version>.dmg` ends with 200, and the sha256 matches.
- `make site-check` reports 200 for /, /privacy.html and /support.html.
- In the VM, install from the downloaded DMG: Gatekeeper opens it without a warning, and the guide shows.

## 12. Rollback and incidents

- **Bad DMG:** delete the release asset (`gh release delete-asset`), mark the release as pre-release or delete it, then ship a patch with a **new** version. Never re-upload with the same version.
- **App Store:** before approval, use *Remove from Review* in ASC. After release, remove the version from sale under Pricing and Availability, or ship a patch. Expedited review is available for critical bugs.
- **Rejected:** read App Review › Messages, fix it, upload a new build number, then attach the new build and resubmit. If the status is stuck at *Waiting for Review*, the Messages tab may hide an automated rejection.
- **China mainland:** if submission is blocked by filing requirements, remove China mainland from Availability.

## 13. Testing the macOS app in the Lume VM (sandbox)

All macOS application GUI testing must happen inside the Lume VM, not on the host Mac.

Environment

- Lume VM: macos-dev
- VM user: lume
- Installation directory: ~/Applications/
- CUA MCP target: cua-driver-vm
- Host CUA target: cua-driver (do not use for app testing).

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
- Never run GUI automation against the host desktop (CLAUDE.md working rules).

## 14. Release evidence

Under `docs/release-evidence/` (published with the site, so only public-safe content):
- `screenshots/`: numbered workflow shots. These also feed the website and the App Store screenshots: 16:10, 2880×1800 or 1440×900, in `packaging/app-store/screenshots/`.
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
| HoldWindow missing from the Accessibility list | It's a sandboxed build. Add it with +, or use the DMG build |
| The grant stops working after a rebuild | Switch HoldWindow off and on in Accessibility (the signature changed) |
| altool `DUPLICATE` / bundle version used | Raise `CFBundleVersion` / `CURRENT_PROJECT_VERSION` |
| Export can't find a profile | `archive.sh` uses `-allowProvisioningUpdates`; Xcode must be signed in |
