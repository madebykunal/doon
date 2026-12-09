#!/bin/sh
set -eu
SWIFT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(cd "$SWIFT_DIR/.." && pwd)"
VERSION="$(sed -n 's/^DOON_VERSION=//p' "$ROOT/version.properties")"
BUILD_NUMBER="$(sed -n 's/^DOON_BUILD=//p' "$ROOT/version.properties")"
WORK="$ROOT/.build/swift/mac"
APP="$WORK/Doon.app"
RELEASES="$ROOT/releases/macos"
MIN=14.0
mkdir -p "$WORK" "$RELEASES"

compile() {
  arch="$1"
  dir="$WORK/$arch"
  mkdir -p "$dir"
  swiftc -module-name DoonCore -emit-module -emit-library -static -parse-as-library -O -wmo \
    -target "$arch-apple-macos$MIN" \
    -emit-module-path "$dir/DoonCore.swiftmodule" -o "$dir/libDoonCore.a" $(find "$SWIFT_DIR/Sources/DoonCore" -name '*.swift')
  swiftc -module-name Doon -parse-as-library -O -wmo -target "$arch-apple-macos$MIN" \
    -I "$dir" -L "$dir" -lDoonCore -lsqlite3 \
    -o "$dir/Doon" $(find "$SWIFT_DIR/Sources/DoonUI" "$SWIFT_DIR/Sources/DoonMac" -name '*.swift')
}

compile arm64
compile x86_64
lipo -create -output "$WORK/Doon" "$WORK/arm64/Doon" "$WORK/x86_64/Doon"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts"
cp "$WORK/Doon" "$APP/Contents/MacOS/Doon"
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
  <key>LSMinimumSystemVersion</key><string>$MIN</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Kunal Singh</string>
</dict>
</plist>
PLIST
codesign --force --deep --options runtime --sign - "$APP"

DMG="$RELEASES/Doon-$VERSION.dmg"
STAGE="$WORK/dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/assets/icons/Doon.icns" "$STAGE/.VolumeIcon.icns"
hdiutil create -volname Doon -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$WORK/rw.dmg" >/dev/null
MOUNT="$(hdiutil attach -readwrite -noverify -noautoopen "$WORK/rw.dmg" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | tail -1)"
SetFile -a C "$MOUNT" 2>/dev/null || xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$MOUNT"
hdiutil detach "$MOUNT" >/dev/null 2>&1
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null 2>&1
rm -rf "$WORK/rw.dmg" "$STAGE"
echo "$DMG"
