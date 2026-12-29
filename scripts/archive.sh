#!/usr/bin/env bash
# Archive HoldWindow with Xcode (automatic signing, team L4F845TMUG) and export
#   build/export-mas/HoldWindow.pkg     Mac App Store package (upload with scripts/upload-mas.sh)
#   build/export-devid/HoldWindow.app   Developer ID app (packaged by scripts/dmg.sh)
# Version and build number come from packaging/project.yml (MARKETING_VERSION / CURRENT_PROJECT_VERSION).
set -euo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null || { echo "install xcodegen: brew install xcodegen"; exit 1; }
(cd packaging && xcodegen generate --quiet)
rm -rf build/HoldWindow.xcarchive build/export-mas build/export-devid
xcodebuild archive -project packaging/HoldWindow.xcodeproj -scheme HoldWindow -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/dd \
  -archivePath build/HoldWindow.xcarchive -allowProvisioningUpdates -quiet
mkdir -p build/export-opts
for method in app-store-connect developer-id; do
  out=$([ "$method" = app-store-connect ] && echo mas || echo devid)
  cat > "build/export-opts/$out.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>$method</string>
<key>destination</key><string>export</string>
<key>teamID</key><string>L4F845TMUG</string>
<key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath build/HoldWindow.xcarchive \
    -exportOptionsPlist "build/export-opts/$out.plist" -exportPath "build/export-$out" \
    -allowProvisioningUpdates -quiet
done
scripts/check-private-api.sh build/export-devid/HoldWindow.app
codesign -d --entitlements - --xml build/export-devid/HoldWindow.app 2>/dev/null | grep -q app-sandbox
pkgutil --check-signature build/export-mas/HoldWindow.pkg | grep -q "3rd Party Mac Developer Installer"
echo "archived: build/export-mas/HoldWindow.pkg, build/export-devid/HoldWindow.app"
