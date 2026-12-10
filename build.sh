#!/bin/bash
# Builds PomoTrack.app into ./build
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/PomoTrack"

APP="build/PomoTrack.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PomoTrack"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Hardened runtime blocks code injection (e.g. DYLD_INSERT_LIBRARIES) into a process
# that holds browser Automation permission.
codesign --force --sign - --options runtime --entitlements Resources/PomoTrack.entitlements "$APP"

echo "Built: $(pwd)/$APP"
