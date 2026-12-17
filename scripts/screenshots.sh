#!/bin/zsh
# Regenerates the README artwork in marketing/readme/ (hero, social preview, feature cards).
# Builds the app, runs it in screenshot mode (demo data only: no real track, calendar, weather,
# location or Bluetooth names; only the app's own notch window is drawn, nothing else on screen),
# keeps the raw captures in marketing/readme/raw and renders the artwork with marketing/readme/render.js.
#   PUPPETEER_PATH=<dir>/node_modules/puppeteer-core scripts/screenshots.sh
# Quit any running Eeeiland first, or both notches will overlap.
set -euo pipefail
cd "${0:A:h}/.."
: "${PUPPETEER_PATH:?set PUPPETEER_PATH to a puppeteer-core install}"
scripts/build.sh
EEEILAND_SCREENSHOTS="$PWD/marketing/readme/raw" build/Eeeiland.app/Contents/MacOS/Eeeiland
rm -f marketing/readme/raw/volume.png   # its icon doesn't survive AppKit's offscreen drawing
node marketing/readme/render.js
