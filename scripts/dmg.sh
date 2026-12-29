#!/usr/bin/env bash
# Build the direct-download DMG from build/export-devid/HoldWindow.app:
# re-sign a copy WITHOUT the App Sandbox entitlement (a sandboxed app is never added to
# System Settings > Accessibility on request, so the setup guide can't work), notarize +
# staple it, then wrap it in a signed, notarized, stapled dist/HoldWindow-<version>.dmg (+ .sha256).
# The Mac App Store pkg stays sandboxed.
# NOTARY_PROFILE is a keychain profile from `xcrun notarytool store-credentials` (default holdwindow-notary).
set -euo pipefail
cd "$(dirname "$0")/.."
NOTARY_PROFILE="${NOTARY_PROFILE:-holdwindow-notary}"
# Pass the keychain explicitly: profile lookup without it fails in some non-interactive shells.
NOTARY_KEYCHAIN="${NOTARY_KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
# The keychain lists this identity twice, so the name alone is ambiguous; sign by SHA-1.
SIGN="${DEVID_SHA1:-$(security find-identity -v -p codesigning | awk '/Developer ID Application: TzuTa Lin/ {print $2; exit}')}"
[ -n "$SIGN" ] || { echo "no Developer ID Application identity"; exit 1; }
rm -rf build/dmg-app && mkdir -p build/dmg-app
ditto build/export-devid/HoldWindow.app build/dmg-app/HoldWindow.app
app=build/dmg-app/HoldWindow.app
codesign --force --options runtime --timestamp --sign "$SIGN" "$app"
if codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q app-sandbox; then echo "still sandboxed"; exit 1; fi
codesign --verify --strict --deep "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
mkdir -p dist
dmg="dist/HoldWindow-$version.dmg"

ditto -c -k --keepParent "$app" dist/notarize-app.zip
xcrun notarytool submit dist/notarize-app.zip --keychain-profile "$NOTARY_PROFILE" --keychain "$NOTARY_KEYCHAIN" --wait | tee dist/notarize-app.log
grep -q 'status: Accepted' dist/notarize-app.log
xcrun stapler staple "$app"
rm -f dist/notarize-app.zip dist/notarize-app.log

rm -rf dist/dmg-staging "$dmg"
mkdir -p dist/dmg-staging
cp -R "$app" dist/dmg-staging/
ln -s /Applications dist/dmg-staging/Applications
hdiutil create -volname HoldWindow -srcfolder dist/dmg-staging -ov -format UDZO "$dmg" >/dev/null
rm -rf dist/dmg-staging
codesign --force --timestamp --sign "$SIGN" "$dmg"
ditto -c -k "$dmg" "$dmg.zip"
xcrun notarytool submit "$dmg.zip" --keychain-profile "$NOTARY_PROFILE" --keychain "$NOTARY_KEYCHAIN" --wait | tee "$dmg.notary.log"
grep -q 'status: Accepted' "$dmg.notary.log"
xcrun stapler staple "$dmg"
rm -f "$dmg.zip" "$dmg.notary.log"
spctl -a -t open --context context:primary-signature -vv "$dmg"
spctl -a -t exec -vv "$app"
(cd dist && shasum -a 256 "$(basename "$dmg")" > "$(basename "$dmg").sha256")
echo "built $dmg"
