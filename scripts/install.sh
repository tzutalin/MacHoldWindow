#!/bin/sh
# Builds, signs and installs HoldWindow into /Applications, then relaunches it.
set -e
cd "$(dirname "$0")/.."
scripts/bundle.sh
pkill -x HoldWindow 2>/dev/null || true
rm -rf /Applications/HoldWindow.app
ditto build/HoldWindow.app /Applications/HoldWindow.app
open /Applications/HoldWindow.app
echo "installed /Applications/HoldWindow.app"
