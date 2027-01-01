#!/usr/bin/env bash
# Compiles a self-test build (with -D NOTELY_SELFTEST) and runs all automated checks
# against a temporary copy of cheatsheet.html so user files are never touched.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Notely"
TEST_DIR="$(mktemp -d -t notely-selftest)"
OUT_DIR="${1:-build/selftest}"
APP="$TEST_DIR/$APP_NAME.app"
TMP_HTML="$TEST_DIR/cheatsheet.html"
TMP_BACKUP="$TEST_DIR/backup"

cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

mkdir -p "$OUT_DIR" "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/cheatsheet.html "$APP/Contents/Resources/cheatsheet.html"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ -f Resources/AppIcon.png ]]; then
  ICONSET="$TEST_DIR/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z $size $size Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
fi

echo "▸ Compiling self-test build"
swiftc -O -swift-version 5 -D NOTELY_SELFTEST \
  -framework AppKit -framework WebKit -framework ServiceManagement \
  -target "$(uname -m)-apple-macos13.0" \
  -o "$APP/Contents/MacOS/$APP_NAME" \
  Sources/*.swift

echo "▸ Ad-hoc signing"
codesign --force --deep --sign - "$APP"
codesign --verify --strict "$APP"

echo "▸ Running self-test"
ABS_OUT="$(cd "$OUT_DIR" && pwd)"
NOTELY_HTML="$TMP_HTML" "$APP/Contents/MacOS/$APP_NAME" --self-test "$ABS_OUT"
