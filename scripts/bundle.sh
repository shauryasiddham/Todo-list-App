#!/usr/bin/env bash
# Builds Tidal in release mode and wraps it in a proper macOS .app bundle.
#
#   ./scripts/bundle.sh             → build/Tidal.app
#   ./scripts/bundle.sh --install   → also copies it to ~/Applications and opens it
#   ./scripts/bundle.sh --zip       → also makes build/Tidal.zip + Tidal.zip.sha256 (used by releases)
#
#   TIDAL_VERSION=1.2.0 ./scripts/bundle.sh   → stamps that version into the app
#
# Needs macOS 26 and Xcode 26 (or its Command Line Tools).
set -euo pipefail
cd "$(dirname "$0")/.."

INSTALL=0
ZIP=0
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    --zip) ZIP=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

APP="build/Tidal.app"

echo "▸ Building (release)…"
swift build -c release --product Tidal
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Tidal" "$APP/Contents/MacOS/Tidal"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [[ -n "${TIDAL_VERSION:-}" ]]; then
  echo "▸ Version $TIDAL_VERSION"
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $TIDAL_VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${TIDAL_BUILD:-$TIDAL_VERSION}" "$APP/Contents/Info.plist"
fi

echo "▸ Making the icon"
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size Resources/AppIcon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double Resources/AppIcon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

echo "▸ Signing (ad-hoc)"
codesign --force --sign - "$APP" >/dev/null
codesign --verify --deep --strict "$APP"

SIZE=$(du -sh "$APP" | cut -f1)
echo "✓ Built $APP ($SIZE)"

if [[ $ZIP == 1 ]]; then
  rm -f build/Tidal.zip build/Tidal.zip.sha256
  ditto -c -k --keepParent "$APP" build/Tidal.zip
  (cd build && shasum -a 256 Tidal.zip > Tidal.zip.sha256)
  echo "✓ Zipped build/Tidal.zip ($(du -h build/Tidal.zip | cut -f1))"
fi

if [[ $INSTALL == 1 ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Tidal.app"
  cp -R "$APP" "$HOME/Applications/Tidal.app"
  echo "✓ Installed to ~/Applications/Tidal.app"
  open "$HOME/Applications/Tidal.app"
fi
