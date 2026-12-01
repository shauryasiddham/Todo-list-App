#!/usr/bin/env bash
# Builds Tidal in release mode and wraps it in a proper macOS .app bundle.
#
#   ./scripts/bundle.sh            → build/Tidal.app
#   ./scripts/bundle.sh --install  → also copies it to ~/Applications and opens it
#
# Needs macOS 26 and Xcode 26 (or its Command Line Tools).
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Tidal.app"

echo "▸ Building (release)…"
swift build -c release --product Tidal
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "▸ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Tidal" "$APP/Contents/MacOS/Tidal"
cp Resources/Info.plist "$APP/Contents/Info.plist"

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

echo "▸ Signing (ad-hoc, for this Mac)"
codesign --force --sign - "$APP" >/dev/null

SIZE=$(du -sh "$APP" | cut -f1)
echo "✓ Built $APP ($SIZE)"

if [[ "${1:-}" == "--install" ]]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Tidal.app"
  cp -R "$APP" "$HOME/Applications/Tidal.app"
  echo "✓ Installed to ~/Applications/Tidal.app"
  open "$HOME/Applications/Tidal.app"
fi
