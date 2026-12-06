#!/bin/bash
# Builds RoomLight.app into ~/Applications.
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/RoomLight.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SRC_DIR/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>RoomLight</string>
    <key>CFBundleDisplayName</key>     <string>RoomLight</string>
    <key>CFBundleExecutable</key>      <string>RoomLight</string>
    <key>CFBundleIdentifier</key>      <string>com.kirtan.roomlight</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>CFBundleShortVersionString</key> <string>1.0</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>LSMinimumSystemVersion</key>  <string>13.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST

# Universal binary: runs natively on Intel and Apple Silicon, so the copy that
# Migration Assistant carries to a new Mac works there without a rebuild.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
for arch in x86_64 arm64; do
    nice -n 10 swiftc -O \
        -target "$arch-apple-macosx13.0" \
        -framework Cocoa -framework ServiceManagement -framework WebKit \
        -o "$TMP/RoomLight-$arch" \
        "$SRC_DIR"/Sources/*.swift
done
lipo -create "$TMP/RoomLight-x86_64" "$TMP/RoomLight-arm64" \
    -output "$APP/Contents/MacOS/RoomLight"

codesign --force --deep --sign - "$APP"

echo "Built: $APP"
