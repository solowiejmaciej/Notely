#!/usr/bin/env bash
# Buduje Notely.app (swiftc, bez Xcode-projektu), podpisuje ad-hoc
# i instaluje do /Applications.
#
#   ./build.sh               – build + instalacja + uruchomienie
#   ./build.sh --no-install  – tylko build do ./build/Notely.app
#   ./build.sh --no-launch   – build + instalacja, bez uruchamiania
#   ./build.sh --universal   – binarka arm64 + x86_64
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Notely"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
MIN_OS="13.0"

INSTALL=1; LAUNCH=1; UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0; LAUNCH=0 ;;
    --no-launch)  LAUNCH=0 ;;
    --universal)  UNIVERSAL=1 ;;
    *) echo "Nieznana opcja: $arg" >&2; exit 2 ;;
  esac
done

if [[ $UNIVERSAL -eq 1 ]]; then ARCHS=(arm64 x86_64); else ARCHS=("$(uname -m)"); fi

echo "▸ Czyszczenie"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SWIFT_FLAGS=(-O -swift-version 5 -framework AppKit -framework WebKit -framework ServiceManagement)
BINARIES=()
for arch in "${ARCHS[@]}"; do
  echo "▸ Kompilacja ($arch)"
  out="$BUILD_DIR/$APP_NAME-$arch"
  swiftc "${SWIFT_FLAGS[@]}" -target "$arch-apple-macos$MIN_OS" -o "$out" Sources/*.swift
  BINARIES+=("$out")
done
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/$APP_NAME"
rm -f "${BINARIES[@]}"

echo "▸ Zasoby"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/cheatsheet.html "$APP/Contents/Resources/cheatsheet.html"
printf 'APPL????' > "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "▸ Podpis ad-hoc"
codesign --force --deep --sign - "$APP"
codesign --verify --strict "$APP"

if [[ $INSTALL -eq 1 ]]; then
  echo "▸ Instalacja do $INSTALL_DIR"
  pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true
  rm -rf "$INSTALL_DIR/$APP_NAME.app"
  ditto "$APP" "$INSTALL_DIR/$APP_NAME.app"
  if [[ $LAUNCH -eq 1 ]]; then
    echo "▸ Uruchamianie"
    open "$INSTALL_DIR/$APP_NAME.app"
  fi
fi

echo "✓ Gotowe: $([[ $INSTALL -eq 1 ]] && echo "$INSTALL_DIR/$APP_NAME.app" || echo "$APP")"
