#!/bin/bash
# Builds SafetyCurtain.bundle (universal). Needs only the Xcode command line tools.
#   ./build.sh            build into ./build
#   ./build.sh install    also copy into Arena's Extra Effects (quit Arena first)
#   ./build.sh install avenue
set -euo pipefail
cd "$(dirname "$0")"

B=build/SafetyCurtain.bundle
rm -rf build && mkdir -p "$B/Contents/MacOS"

clang -bundle -fobjc-arc -O2 -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
  -Wno-deprecated-declarations -fvisibility=hidden \
  -framework Cocoa -framework QuartzCore -framework OpenGL \
  -o "$B/Contents/MacOS/SafetyCurtain" SafetyCurtain.m

cat > "$B/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>SafetyCurtain</string>
	<key>CFBundleIdentifier</key><string>fyi.cold.ffgl.SafetyCurtain</string>
	<key>CFBundleName</key><string>SafetyCurtain</string>
	<key>CFBundlePackageType</key><string>BNDL</string>
	<key>CFBundleShortVersionString</key><string>1.1</string>
	<key>CFBundleVersion</key><string>2</string>
	<key>LSMinimumSystemVersion</key><string>11.0</string>
</dict>
</plist>
EOF

codesign --force --sign - "$B"
echo "Built $B"

if [ "${1:-}" = "install" ]; then
  APP="Resolume Arena"; [ "${2:-}" = "avenue" ] && APP="Resolume Avenue"
  if pgrep -xq Arena || pgrep -xq Avenue; then echo "Quit Resolume first."; exit 1; fi
  DEST="$HOME/Documents/$APP/Extra Effects/Safety Curtain"
  mkdir -p "$DEST"
  rm -rf "$DEST/SafetyCurtain.bundle"
  cp -R "$B" "$DEST/"
  echo "Installed to $DEST"
fi
