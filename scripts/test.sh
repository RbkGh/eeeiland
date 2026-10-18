#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Command Line Tools keep Swift Testing outside SwiftPM's default paths; plain `swift test` runs zero tests.
D=/Library/Developer/CommandLineTools/Library/Developer
exec swift test -Xswiftc -F -Xswiftc "$D/Frameworks" -Xlinker -F -Xlinker "$D/Frameworks" \
  -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
