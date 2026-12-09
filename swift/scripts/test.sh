#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
DEV="$(xcode-select -p)"
case "$DEV" in
  *CommandLineTools*) FW="$DEV/Library/Developer/Frameworks"; LIB="$DEV/Library/Developer/usr/lib"; PLUGINS="$DEV/usr/lib/swift/host/plugins/testing" ;;
  *) FW="$DEV/Platforms/MacOSX.platform/Developer/Library/Frameworks"; LIB="$DEV/Platforms/MacOSX.platform/Developer/usr/lib"; PLUGINS="$DEV/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing" ;;
esac
OUT="$ROOT/.build/swift/tests"
mkdir -p "$OUT"
printf 'import Testing\n@main struct Runner { static func main() async { await Testing.__swiftPMEntryPoint() as Never } }\n' > "$OUT/Runner.swift"
swiftc -module-name DoonCore -emit-module -emit-library -static -parse-as-library -enable-testing \
  -emit-module-path "$OUT/DoonCore.swiftmodule" -o "$OUT/libDoonCore.a" $(find Sources/DoonCore -name '*.swift')
swiftc -parse-as-library -I "$OUT" -L "$OUT" -lDoonCore -lsqlite3 -F "$FW" -plugin-path "$PLUGINS" \
  -Xlinker -rpath -Xlinker "$FW" -Xlinker -rpath -Xlinker "$LIB" \
  -o "$OUT/DoonCoreTests" "$PWD"/Tests/DoonCoreTests/*.swift "$OUT/Runner.swift"
"$OUT/DoonCoreTests"
