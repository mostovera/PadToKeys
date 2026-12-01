#!/bin/bash
# Builds PadToKeys.app next to this script.
set -euo pipefail
cd "$(dirname "$0")"

APP="PadToKeys.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
bash Icon/make_icon.sh >/dev/null
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Translations: Localization/<language>.strings -> Resources/<language>.lproj/Localizable.strings
for f in Localization/*.strings; do
    lang="$(basename "$f" .strings)"
    mkdir -p "$APP/Contents/Resources/$lang.lproj"
    cp "$f" "$APP/Contents/Resources/$lang.lproj/Localizable.strings"
done
# Universal binary: runs natively on Apple Silicon and Intel Macs.
clang -fobjc-arc -O2 -mmacosx-version-min=12.0 -arch arm64 -arch x86_64 main.m \
    -framework Cocoa -framework Carbon -framework GameController -framework IOKit -framework ApplicationServices \
    -o "$APP/Contents/MacOS/PadToKeys"
codesign --force --sign - "$APP"
echo "Built: $PWD/$APP"
