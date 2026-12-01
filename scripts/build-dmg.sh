#!/usr/bin/env bash
# Build Deskboard di Mac kamu sendiri lalu kemas jadi DMG.
#
#   ./scripts/build-dmg.sh               → ditandatangani dengan Team-mu (Apple Development).
#                                          Semua fitur jalan (login Google, widget macOS). Untuk dipakai sendiri.
#   ./scripts/build-dmg.sh developer-id  → Developer ID (butuh Apple Developer Program berbayar),
#                                          bisa dibagikan ke orang lain. Kalau NOTARY_PROFILE di-set,
#                                          DMG sekaligus dinotarisasi & di-staple.
#
# Syarat: Xcode, `brew install xcodegen`, dan DEVELOPMENT_TEAM terisi di Config/Deskboard.xcconfig
# atau Config/Local.xcconfig.
set -euo pipefail

cd "$(dirname "$0")/.."
MODE="${1:-development}"
BUILD_DIR="build"
ARCHIVE="$BUILD_DIR/Deskboard.xcarchive"

command -v xcodegen >/dev/null || { echo "❌ XcodeGen belum terpasang: brew install xcodegen"; exit 1; }

echo "▶︎ Generate project…"
xcodegen generate --quiet

echo "▶︎ Archive (Release)…"
rm -rf "$ARCHIVE"
xcodebuild \
  -project Deskboard.xcodeproj \
  -scheme Deskboard \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  -quiet \
  archive

if [[ "$MODE" == "developer-id" ]]; then
  echo "▶︎ Export Developer ID…"
  OPTIONS="$BUILD_DIR/ExportOptions.plist"
  cat > "$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
  rm -rf "$BUILD_DIR/export"
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportPath "$BUILD_DIR/export" \
    -exportOptionsPlist "$OPTIONS" \
    -allowProvisioningUpdates \
    -quiet
  APP="$BUILD_DIR/export/Deskboard.app"
else
  APP="$ARCHIVE/Products/Applications/Deskboard.app"
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="$BUILD_DIR/Deskboard-$VERSION.dmg"

echo "▶︎ Membuat DMG…"
STAGE="$BUILD_DIR/dmg-stage"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Deskboard" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

if [[ "$MODE" == "developer-id" && -n "${NOTARY_PROFILE:-}" ]]; then
  echo "▶︎ Notarisasi (profil: $NOTARY_PROFILE)…"
  codesign --sign "Developer ID Application" --timestamp "$DMG"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
fi

echo "✅ Selesai: $DMG"
open -R "$DMG" 2>/dev/null || true
