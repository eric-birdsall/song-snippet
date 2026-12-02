#!/bin/bash
# Builds "Song Snippet.app" (game + icon + launcher) and installs it in /Applications.
# Re-run after editing index.html so the app picks up the change.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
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

echo "• Compiling"
swiftc -O -o "$TMP/SongSnippet" tools/SongSnippetApp.swift

echo "• Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/web"
cp "$TMP/SongSnippet" "$APP/Contents/MacOS/SongSnippet"
cp "$TMP/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp index.html "$APP/Contents/Resources/web/index.html"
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
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep -s - "$APP"

if [[ "${1:-}" != "--no-install" ]]; then
  echo "• Installing to /Applications"
  rm -rf "/Applications/Song Snippet.app"
  cp -R "$APP" "/Applications/Song Snippet.app"
fi
echo "Done: $APP"
