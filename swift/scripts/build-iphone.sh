#!/bin/sh
set -eu
SWIFT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(cd "$SWIFT_DIR/.." && pwd)"
VERSION="$(sed -n 's/^DOON_VERSION=//p' "$ROOT/version.properties")"
WORK="$ROOT/.build/swift/iphone"
RELEASES="$ROOT/releases/iphone"
TEAM="${DOON_TEAM_ID:?Set DOON_TEAM_ID to your Apple Developer team ID}"
DESTINATION=export
if [ "${1:-}" = "--upload" ]; then DESTINATION=upload; fi
rm -rf "$WORK/Doon.xcarchive" "$WORK/export"
mkdir -p "$WORK" "$RELEASES"

xcodebuild archive \
  -project "$SWIFT_DIR/iPhone/Doon.xcodeproj" \
  -scheme Doon \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$WORK/Doon.xcarchive" \
  -derivedDataPath "$WORK/DerivedData" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM"

cat > "$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DESTINATION</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive \
  -archivePath "$WORK/Doon.xcarchive" \
  -exportPath "$WORK/export" \
  -exportOptionsPlist "$WORK/ExportOptions.plist" \
  -allowProvisioningUpdates

if [ "$DESTINATION" = export ]; then
  mv "$WORK/export/Doon.ipa" "$RELEASES/Doon-$VERSION.ipa"
  echo "$RELEASES/Doon-$VERSION.ipa"
else
  echo "Uploaded Doon $VERSION to App Store Connect for TestFlight."
fi
