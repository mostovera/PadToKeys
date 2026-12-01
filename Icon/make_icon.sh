#!/bin/bash
# Draws the app icon: Icon/AppIcon.icns from Icon/make_icon.m. build.sh runs this.
# The .icns is not committed: it contains Apple's emoji artwork, so each Mac draws its own.
set -euo pipefail
cd "$(dirname "$0")"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
clang -fobjc-arc -O2 make_icon.m -framework Cocoa -o "$TMP/make_icon"
"$TMP/make_icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o AppIcon.icns
echo "Built: $PWD/AppIcon.icns"
