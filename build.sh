#!/bin/bash
# Builds everything (universal arm64 + x86_64). Needs only the Xcode command line tools.
#
#   ./build.sh                  build/Safety Curtain/      the plugin folder
#                               build/Safety Curtain.app   the installer / control app (carries the folder)
#   ./build.sh install          also copy the plugin folder into Arena's Extra Effects (quit Resolume first)
#   ./build.sh install avenue   same, for Avenue
#   ./build.sh app              only re-assemble and re-sign the app from the existing plugin folder
#
# Set SIGN_ID="Developer ID Application: Name (TEAMID)" to sign for distribution
# (default is an ad-hoc signature, which only works on the Mac that built it).
set -euo pipefail
cd "$(dirname "$0")"

VERSION=1.4.0
OUT="build/Safety Curtain"
B="$OUT/SafetyCurtain.bundle"
APPDIR="build/Safety Curtain.app"

CFLAGS=(-fobjc-arc -O2 -arch arm64 -arch x86_64 -mmacosx-version-min=11.0
        -Wall -Wno-deprecated-declarations -Wno-unused-function -fvisibility=hidden)

plist() {  # plist <file> <executable> <identifier> <package type> [extra xml]
  cat > "$1" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>$2</string>
	<key>CFBundleIdentifier</key><string>$3</string>
	<key>CFBundleName</key><string>$2</string>
	<key>CFBundlePackageType</key><string>$4</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>$VERSION</string>
	<key>LSMinimumSystemVersion</key><string>11.0</string>
	${5:-}
</dict>
</plist>
PLIST
}

sign() { # sign <path> [identifier]
  local id=(); [ -n "${2:-}" ] && id=(--identifier "$2")
  if [ -n "${SIGN_ID:-}" ]; then codesign --force --options runtime --timestamp --sign "$SIGN_ID" ${id[@]+"${id[@]}"} "$1" 2>/dev/null
  else codesign --force --sign - ${id[@]+"${id[@]}"} "$1" 2>/dev/null; fi
}

build_plugin_folder() {
  rm -rf build
  mkdir -p "$B/Contents/MacOS" "$B/Contents/Helpers"

  clang -bundle "${CFLAGS[@]}" -framework Cocoa -framework QuartzCore -framework OpenGL \
    -o "$B/Contents/MacOS/SafetyCurtain" src/Plugin.m
  clang "${CFLAGS[@]}" -framework Cocoa -framework QuartzCore \
    -o "$B/Contents/Helpers/SafetyCurtainHelper" src/Helper.m
  plist "$B/Contents/Info.plist" SafetyCurtain fyi.cold.ffgl.SafetyCurtain BNDL

  # Curtain Up / Curtain Down: the helper binary under another name (it picks its job from the name).
  for NAME in "Curtain Up" "Curtain Down"; do
    A="$OUT/$NAME.app"
    mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
    cp "$B/Contents/Helpers/SafetyCurtainHelper" "$A/Contents/MacOS/$NAME"
    cp "assets/$(echo "$NAME" | tr -d ' ').icns" "$A/Contents/Resources/AppIcon.icns"
    plist "$A/Contents/Info.plist" "$NAME" "fyi.cold.safetycurtain.$(echo "$NAME" | tr -d ' ' | tr A-Z a-z)" APPL \
          "<key>LSUIElement</key><true/><key>CFBundleIconFile</key><string>AppIcon</string>"
  done
  cp settings.txt "$OUT/settings.txt"

  sign "$B/Contents/Helpers/SafetyCurtainHelper" fyi.cold.safetycurtain.helper
  sign "$B"
  sign "$OUT/Curtain Up.app"
  sign "$OUT/Curtain Down.app"
  echo "Built $OUT"
}

build_app() {   # the installer / control app, with the plugin folder inside it
  rm -rf "$APPDIR"
  mkdir -p "$APPDIR/Contents/MacOS" "$APPDIR/Contents/Resources"
  clang "${CFLAGS[@]}" -framework Cocoa -o "$APPDIR/Contents/MacOS/Safety Curtain" src/App.m
  cp assets/SafetyCurtain.icns "$APPDIR/Contents/Resources/AppIcon.icns"
  ditto "$OUT" "$APPDIR/Contents/Resources/Safety Curtain"
  plist "$APPDIR/Contents/Info.plist" "Safety Curtain" fyi.cold.safetycurtain.app APPL \
        "<key>CFBundleIconFile</key><string>AppIcon</string><key>NSHighResolutionCapable</key><true/><key>NSDocumentsFolderUsageDescription</key><string>Safety Curtain installs its plugin into the Resolume folder in Documents.</string>"
  sign "$APPDIR"
  echo "Built $APPDIR"
}

if [ "${1:-}" = "app" ]; then build_app; exit 0; fi

build_plugin_folder
build_app

if [ "${1:-}" = "install" ]; then
  APP="Resolume Arena"; [ "${2:-}" = "avenue" ] && APP="Resolume Avenue"
  if pgrep -xq Arena || pgrep -xq Avenue; then echo "Quit Resolume first."; exit 1; fi
  DEST="$HOME/Documents/$APP/Extra Effects/Safety Curtain"
  mkdir -p "$DEST"
  KEEP=""; [ -f "$DEST/settings.txt" ] && { KEEP="build/settings.keep"; cp "$DEST/settings.txt" "$KEEP"; }
  ditto "$OUT" "$DEST"                       # overwrites program files, leaves your image alone
  [ -n "$KEEP" ] && cp "$KEEP" "$DEST/settings.txt"   # and keeps your settings
  echo "Installed to $DEST"
fi
