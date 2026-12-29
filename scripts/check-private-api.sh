#!/usr/bin/env bash
# Fail if the app binary references known private Apple APIs (App Review guideline 2.5.1).
set -euo pipefail
bin="$1/Contents/MacOS/HoldWindow"
if nm -u "$bin" | grep -E '^_(_AX|CGS|SLS)|_AXUIElementGetWindow' ; then
  echo "private API symbols found in $bin"; exit 1
fi
if strings "$bin" | grep -E '_AXUIElementGetWindow|CGSCopy|SLSCopy'; then
  echo "private API names found in $bin strings"; exit 1
fi
echo "private API check: clean"
