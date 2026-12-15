#!/usr/bin/env bash
# Builds the app, then wraps it in build/Eeeiland-<version>.dmg (app + Applications link + first-launch notes)
# and zips the DMG for GitHub Releases.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' BundleSupport/App-Info.plist)"
NAME="Eeeiland-$VERSION"
STAGE="$(mktemp -d)/Eeeiland"
mkdir -p "$STAGE"

ditto build/Eeeiland.app "$STAGE/Eeeiland.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read Me First.txt" <<TXT
Eeeiland $VERSION: the Dynamic Island for your Mac's notch.

1. Drag Eeeiland onto Applications.
2. Open Eeeiland from Applications. macOS will say it can't verify the app (it isn't notarized):
   click Done, then open System Settings > Privacy & Security and click "Open Anyway" next to Eeeiland.
   (Or run in Terminal:  xattr -dr com.apple.quarantine /Applications/Eeeiland.app )
3. Follow the first-launch tour to turn on the features you want.

Requires macOS 15 or later on an Apple silicon Mac.
Source, docs and issues: see the GitHub repository this download came from.
TXT

rm -f "build/$NAME.dmg" "build/$NAME.dmg.zip"
hdiutil create -quiet -volname "Eeeiland $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "build/$NAME.dmg"
(cd build && ditto -c -k --keepParent "$NAME.dmg" "$NAME.dmg.zip")
shasum -a 256 "build/$NAME.dmg.zip"
