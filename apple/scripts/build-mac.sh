#!/bin/sh
# Builds Doon.app and a DMG with swiftc, so only the Command Line Tools are needed (no Xcode, no SwiftPM).
# Output: apple/build/Doon.app and apple/build/Doon-<version>.dmg. Pass --no-dmg to skip the disk image.
set -eu
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
VERSION="$(sed -n 's/^doon.version=//p' "$ROOT/version.properties")"
BUILD_NUMBER="$(sed -n 's/^doon.versionCode=//p' "$ROOT/version.properties")"
OUT=.build/mac
APP=build/Doon.app
MIN=14.0
mkdir -p "$OUT" build

compile() {
  arch="$1"
  dir="$OUT/$arch"
  mkdir -p "$dir"
  swiftc -module-name DoonCore -emit-module -emit-library -static -parse-as-library -O -wmo \
    -target "$arch-apple-macos$MIN" \
    -emit-module-path "$dir/DoonCore.swiftmodule" -o "$dir/libDoonCore.a" Sources/DoonCore/*/*.swift
  swiftc -module-name Doon -parse-as-library -O -wmo -target "$arch-apple-macos$MIN" \
    -I "$dir" -L "$dir" -lDoonCore -lsqlite3 \
    -o "$dir/Doon" $(find Sources/DoonMac -name '*.swift')
}

compile arm64
compile x86_64
lipo -create -output "$OUT/Doon" "$OUT/arm64/Doon" "$OUT/x86_64/Doon"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts"
cp "$OUT/Doon" "$APP/Contents/MacOS/Doon"
cp "$ROOT"/assets/fonts/*.ttf "$APP/Contents/Resources/Fonts/"
cp "$ROOT/assets/icons/Doon.icns" "$APP/Contents/Resources/Doon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Doon</string>
  <key>CFBundleDisplayName</key><string>Doon</string>
  <key>CFBundleIdentifier</key><string>com.madebykunal.doon</string>
  <key>CFBundleExecutable</key><string>Doon</string>
  <key>CFBundleIconFile</key><string>Doon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>DoonVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Kunal Singh</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP"

if [ "${1:-}" = "--no-dmg" ]; then exit 0; fi
DMG="build/Doon-$VERSION.dmg"
STAGE="$OUT/dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/assets/icons/Doon.icns" "$STAGE/.VolumeIcon.icns"
hdiutil create -volname Doon -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$OUT/rw.dmg" >/dev/null
MOUNT="$(hdiutil attach -readwrite -noverify -noautoopen "$OUT/rw.dmg" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -1)"
SetFile -a C "$MOUNT" 2>/dev/null || xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$MOUNT"
hdiutil detach "$MOUNT" >/dev/null 2>&1
hdiutil convert "$OUT/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null 2>&1
rm -f "$OUT/rw.dmg"
echo "$DMG"
