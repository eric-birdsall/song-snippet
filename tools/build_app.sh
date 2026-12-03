#!/bin/bash
# Builds "Song Snippet.app" (game + icon + launcher) and installs it in /Applications.
# Re-run after editing index.html so the app picks up the change.
#
#   tools/build_app.sh                    build and install in /Applications
#   tools/build_app.sh --no-install       build only
#   tools/build_app.sh --release 1.1      build only, plus dist/Song-Snippet-1.1.dmg to share
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
MODE="${1:-}"
VERSION="${2:-1.0}"
APP="$ROOT/Song Snippet.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "• Drawing icon"
swift tools/make_icon.swift "$TMP/icon.png"
mkdir "$TMP/AppIcon.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$TMP/AppIcon.icns"

echo "• Compiling (Apple silicon + Intel)"
swiftc -O -target arm64-apple-macos12 -o "$TMP/SongSnippet-arm64" tools/SongSnippetApp.swift
swiftc -O -target x86_64-apple-macos12 -o "$TMP/SongSnippet-x86_64" tools/SongSnippetApp.swift
lipo -create -output "$TMP/SongSnippet" "$TMP/SongSnippet-arm64" "$TMP/SongSnippet-x86_64"

echo "• Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/web"
cp "$TMP/SongSnippet" "$APP/Contents/MacOS/SongSnippet"
cp "$TMP/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp index.html manifest.webmanifest sw.js "$APP/Contents/Resources/web/"
cp -R icons "$APP/Contents/Resources/web/icons"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Song Snippet</string>
  <key>CFBundleDisplayName</key><string>Song Snippet</string>
  <key>CFBundleIdentifier</key><string>local.songsnippet.app</string>
  <key>CFBundleExecutable</key><string>SongSnippet</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>__VERSION__</string>
  <key>CFBundleVersion</key><string>__VERSION__</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
sed -i '' "s/__VERSION__/$VERSION/g" "$APP/Contents/Info.plist"
codesign --force --deep -s - "$APP"

if [[ "$MODE" == "--release" ]]; then
  echo "• Packaging disk image"
  mkdir -p dist "$TMP/dmg"
  cp -R "$APP" "$TMP/dmg/"
  ln -s /Applications "$TMP/dmg/Applications"
  DMG="dist/Song-Snippet-$VERSION.dmg"
  rm -f "$DMG"
  hdiutil create -quiet -volname "Song Snippet" -srcfolder "$TMP/dmg" -fs HFS+ -format UDZO "$DMG"
  echo "Done: $ROOT/$DMG"
  exit 0
fi

if [[ "$MODE" != "--no-install" ]]; then
  echo "• Installing to /Applications"
  rm -rf "/Applications/Song Snippet.app"
  cp -R "$APP" "/Applications/Song Snippet.app"
fi
echo "Done: $APP"
