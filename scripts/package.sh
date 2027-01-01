#!/usr/bin/env bash
# Builds a universal (arm64 + x86_64) Notely.app and packages it for GitHub Releases:
#   - build/release/Notely-<version>-macOS.dmg  (drag-to-Applications installer)
#   - build/release/Notely-<version>-macOS.zip  (direct archive alternative)
#   - build/release/SHA256SUMS.txt              (checksums)
#
# Usage: ./scripts/package.sh [version]   (defaults to CFBundleShortVersionString in Info.plist)
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Notely"
VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)}"
RELEASE_DIR="build/release"
STAGING="build/dmg-staging"
APP="build/$APP_NAME.app"
DMG="$RELEASE_DIR/$APP_NAME-$VERSION-macOS.dmg"
ZIP="$RELEASE_DIR/$APP_NAME-$VERSION-macOS.zip"

echo "▸ Building universal $APP_NAME $VERSION"
./build.sh --no-install --universal

echo "▸ Verifying architecture and signature"
lipo -info "$APP/Contents/MacOS/$APP_NAME"
codesign --verify --strict --deep "$APP"

rm -rf "$RELEASE_DIR" "$STAGING"
mkdir -p "$RELEASE_DIR" "$STAGING"

echo "▸ Creating DMG"
ditto "$APP" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO -imagekey zlib-level=9 "$DMG" >/dev/null
rm -rf "$STAGING"

echo "▸ Creating ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

echo "▸ Generating SHA-256 checksums"
(cd "$RELEASE_DIR" && shasum -a 256 "$(basename "$DMG")" "$(basename "$ZIP")" > SHA256SUMS.txt)

echo "▸ Verifying DMG"
hdiutil verify "$DMG" >/dev/null

echo "✓ Release artifacts ready in $RELEASE_DIR:"
ls -lh "$RELEASE_DIR"
cat "$RELEASE_DIR/SHA256SUMS.txt"
