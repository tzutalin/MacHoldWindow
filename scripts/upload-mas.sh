#!/usr/bin/env bash
# Upload build/export-mas/HoldWindow.pkg to App Store Connect. This only delivers the build:
# attaching it to a version and submitting for review happen in App Store Connect.
# Needs:
#   ASC_APP_ID    numeric Apple ID of the app (App Store Connect > App Information)
#   APP_PASSWORD  app-specific password for APPLE_ID, from the environment or a git-ignored secrets.env
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f secrets.env ] && . ./secrets.env
APPLE_ID="${APPLE_ID:-tzu.ta.lin@gmail.com}"
: "${ASC_APP_ID:?set ASC_APP_ID (App Store Connect > App Information > Apple ID)}"
: "${APP_PASSWORD:?set APP_PASSWORD (app-specific password) in the environment or secrets.env}"
pkg=build/export-mas/HoldWindow.pkg
info=build/HoldWindow.xcarchive/Products/Applications/HoldWindow.app/Contents/Info.plist
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$info")
pkgutil --check-signature "$pkg" | grep -q "3rd Party Mac Developer Installer"
echo "uploading HoldWindow $version ($build)..."
APP_PASSWORD="$APP_PASSWORD" xcrun altool --upload-package "$pkg" -t macos \
  --apple-id "$ASC_APP_ID" --bundle-id com.tzutalin.HoldWindow \
  --bundle-short-version-string "$version" --bundle-version "$build" \
  -u "$APPLE_ID" -p @env:APP_PASSWORD
echo "uploaded $version ($build). Apple processes it in 10-30 minutes; then attach it to the version in App Store Connect."
