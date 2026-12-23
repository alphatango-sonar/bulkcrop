#!/usr/bin/env bash
# Build build/bulkcrop.app for this Mac (ad-hoc signed). Command Line Tools are enough.
#   scripts/build.sh --install   also copies it to /Applications, or ~/Applications without admin rights
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product bulkcrop
APP="build/bulkcrop.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/bulkcrop" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
swift scripts/make-icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset
codesign --force --sign - "$APP"
codesign --verify "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    DEST=/Applications
    [[ -w "$DEST" ]] || DEST="$HOME/Applications"
    mkdir -p "$DEST"
    rm -rf "$DEST/bulkcrop.app"
    cp -R "$APP" "$DEST/"
    echo "Installed $DEST/bulkcrop.app"
fi
