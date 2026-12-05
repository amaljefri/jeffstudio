#!/bin/bash
# Builds a universal (arm64 + x86_64) JeffStudio.app and packs it into dist/JeffStudio.dmg.
# Needs macOS with Xcode command line tools. Run from anywhere.
set -euo pipefail
cd "$(dirname "$0")"

rm -rf dist
mkdir -p dist

echo "== Compile (universal)"
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
BIN="$BIN_DIR/JeffStudio"
lipo -info "$BIN"

echo "== Bundle"
APP=dist/JeffStudio.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/JeffStudio"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "== Icon"
ICON_PNG=dist/icon-1024.png
swift Tools/make-icon.swift "$ICON_PNG"
ICONSET=dist/AppIcon.iconset
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ICON_PNG" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$ICON_PNG" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "== Ad-hoc sign (no Apple Developer account)"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP"

echo "== DMG"
STAGE=dist/dmg
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "README-Mac.txt" "$STAGE/اقرأني - Read me.txt"
hdiutil create -volname "JeffStudio" -srcfolder "$STAGE" -ov -format UDZO dist/JeffStudio.dmg
ls -lh dist/JeffStudio.dmg
