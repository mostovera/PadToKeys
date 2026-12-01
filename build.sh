#!/bin/bash
# Builds PadToKeys.app next to this script.
set -euo pipefail
cd "$(dirname "$0")"

APP="PadToKeys.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
clang -fobjc-arc -O2 -mmacosx-version-min=12.0 main.m \
    -framework Cocoa -framework GameController -framework IOKit -framework ApplicationServices \
    -o "$APP/Contents/MacOS/PadToKeys"
codesign --force --sign - "$APP"
echo "Built: $PWD/$APP"
