#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# With full Xcode selected, plain `swift test` finds Swift Testing. Command Line Tools alone keep it outside
# SwiftPM's default paths (plain `swift test` then runs zero tests), so point the build at it explicitly.
if [[ "$(xcode-select -p)" == *CommandLineTools* ]]; then
  D=/Library/Developer/CommandLineTools/Library/Developer
  exec swift test -Xswiftc -F -Xswiftc "$D/Frameworks" -Xlinker -F -Xlinker "$D/Frameworks" \
    -Xlinker -rpath -Xlinker "$D/Frameworks" -Xlinker -rpath -Xlinker "$D/usr/lib" "$@"
fi
exec swift test "$@"
