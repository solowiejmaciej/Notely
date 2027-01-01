#!/usr/bin/env bash
# Builds Notely.app with swiftc (no Xcode project), generates the app icon,
# signs it ad-hoc and installs it to /Applications.
#
#   ./build.sh               – build + install + launch
#   ./build.sh --no-install  – build only, into ./build/Notely.app
#   ./build.sh --no-launch   – build + install, without launching
#   ./build.sh --universal   – arm64 + x86_64 binary
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Notely"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
MIN_OS="13.0"
ICON_SRC="Resources/AppIcon.png"

INSTALL=1; LAUNCH=1; UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0; LAUNCH=0 ;;
    --no-launch)  LAUNCH=0 ;;
    --universal)  UNIVERSAL=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

if [[ $UNIVERSAL -eq 1 ]]; then ARCHS=(arm64 x86_64); else ARCHS=("$(uname -m)"); fi

echo "▸ Cleaning"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SWIFT_FLAGS=(-O -swift-version 5 -framework AppKit -framework WebKit -framework ServiceManagement)
BINARIES=()
for arch in "${ARCHS[@]}"; do
  echo "▸ Compiling ($arch)"
  out="$BUILD_DIR/$APP_NAME-$arch"
  swiftc "${SWIFT_FLAGS[@]}" -target "$arch-apple-macos$MIN_OS" -o "$out" Sources/*.swift
  BINARIES+=("$out")
done
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/$APP_NAME"
rm -f "${BINARIES[@]}"

echo "▸ Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/cheatsheet.html "$APP/Contents/Resources/cheatsheet.html"
printf 'APPL????' > "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

if [[ -f "$ICON_SRC" ]]; then
  echo "▸ App icon"
  ICONSET="$BUILD_DIR/AppIcon.iconset"
  rm -rf "$ICONSET"; mkdir -p "$ICONSET"
  for size in 16 32 128 256 512; do
    sips -z $size $size "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$ICON_SRC" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET"
fi

echo "▸ Ad-hoc signing"
codesign --force --deep --sign - "$APP"
codesign --verify --strict "$APP"

if [[ $INSTALL -eq 1 ]]; then
  echo "▸ Installing to $INSTALL_DIR"
  pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true
  rm -rf "$INSTALL_DIR/$APP_NAME.app"
  ditto "$APP" "$INSTALL_DIR/$APP_NAME.app"
  # Refresh Finder / Launch Services so the new icon shows up immediately.
  touch "$INSTALL_DIR/$APP_NAME.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "$INSTALL_DIR/$APP_NAME.app" >/dev/null 2>&1 || true
  if [[ $LAUNCH -eq 1 ]]; then
    echo "▸ Launching"
    open "$INSTALL_DIR/$APP_NAME.app"
  fi
fi

echo "✓ Done: $([[ $INSTALL -eq 1 ]] && echo "$INSTALL_DIR/$APP_NAME.app" || echo "$APP")"
