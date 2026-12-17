#!/bin/zsh
# Regenerates the README screenshots in marketing/screenshots/.
# Builds the app, runs it in screenshot mode (demo data only: no real track, calendar, weather,
# location or Bluetooth names; only the app's own notch window is drawn, nothing else on screen),
# then frames each capture on a generated desktop with marketing/screenshots/frame.js.
#   PUPPETEER_PATH=<dir>/node_modules/puppeteer-core scripts/screenshots.sh
# Quit any running Eeeiland first, or both notches will overlap.
set -euo pipefail
cd "${0:A:h}/.."
: "${PUPPETEER_PATH:?set PUPPETEER_PATH to a puppeteer-core install}"
scripts/build.sh
raw=$(mktemp -d)
EEEILAND_SCREENSHOTS="$raw" build/Eeeiland.app/Contents/MacOS/Eeeiland
node marketing/screenshots/frame.js "$raw" marketing/screenshots
rm -rf "$raw"
