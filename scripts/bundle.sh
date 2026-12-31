#!/usr/bin/env bash
# Build HoldWindow in release mode, assemble build/HoldWindow.app and sign it
# with a stable identity so the Accessibility permission survives rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)/HoldWindow"
app=build/HoldWindow.app

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/HoldWindow"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp -R Resources/*.lproj "$app/Contents/Resources/"
codesign --force --sign "${SIGN_IDENTITY:-Apple Development}" --options runtime "$app"
echo "built $app"
