#!/usr/bin/env bash
# Builds release binaries and assembles an ad-hoc signed build/Eeeiland.app (spec §4.2).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product Eeeiland
swift build -c release --product EeeilandHelper
BIN="$(swift build -c release --show-bin-path)"

APP=build/Eeeiland.app
XPC="$APP/Contents/XPCServices/EeeilandHelper.xpc"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$XPC/Contents/MacOS"

cp BundleSupport/App-Info.plist "$APP/Contents/Info.plist"
cp BundleSupport/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp "$BIN/Eeeiland" "$APP/Contents/MacOS/Eeeiland"
cp BundleSupport/Helper-Info.plist "$XPC/Contents/Info.plist"
cp "$BIN/EeeilandHelper" "$XPC/Contents/MacOS/EeeilandHelper"

# Inside-out signing: the nested helper first, then the app (no --deep).
codesign -s - --force --identifier com.apple.controlcenter.EeeilandHelper "$XPC"
codesign -s - --force --identifier com.eeeiland.app "$APP"

echo "$APP"
