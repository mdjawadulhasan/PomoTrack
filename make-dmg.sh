#!/bin/bash
# Builds the app and packs it into build/PomoTrack.dmg, a normal Mac installer:
# open it and drag PomoTrack into Applications.
set -euo pipefail
cd "$(dirname "$0")"

./build.sh

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto build/PomoTrack.app "$STAGE/PomoTrack.app"
ln -s /Applications "$STAGE/Applications"

rm -f build/PomoTrack.dmg
hdiutil create -quiet -volname PomoTrack -srcfolder "$STAGE" -format UDZO build/PomoTrack.dmg
echo "Made: $(pwd)/build/PomoTrack.dmg"
