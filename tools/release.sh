#!/bin/bash
# Builds the signed, notarized release files:
#   build/SafetyCurtain.zip          Safety Curtain.app  (what most people download)
#   build/SafetyCurtain-folder.zip   the plugin folder, for installing by hand
#
#   SIGN_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=safety-curtain tools/release.sh
#
# One-time setup is described in docs/developing.md ("Release").
# Notarization happens twice: first the plugin folder, so the copies that end up
# in Extra Effects carry their own ticket, then the app that contains them.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${SIGN_ID:?Set SIGN_ID to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to your notarytool keychain profile}"

notarize() { xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait | grep -E "status:|id:" | tail -2; }
staple()   { xcrun stapler staple "$1" >/dev/null && echo "stapled $(basename "$1")" || echo "note: could not staple $1"; }

./build.sh
OUT="build/Safety Curtain"
APP="build/Safety Curtain.app"

# 1. the plugin folder
ditto -c -k --keepParent "$OUT" build/upload-folder.zip
notarize build/upload-folder.zip
staple "$OUT/SafetyCurtain.bundle"; staple "$OUT/Curtain Up.app"; staple "$OUT/Curtain Down.app"
ditto -c -k --keepParent "$OUT" build/SafetyCurtain-folder.zip

# 2. the app, rebuilt around the stapled folder
./build.sh app
ditto -c -k --keepParent "$APP" build/upload-app.zip
notarize build/upload-app.zip
staple "$APP"
ditto -c -k --keepParent "$APP" build/SafetyCurtain.zip

codesign --verify --deep --strict "$APP"
spctl --assess --type execute -v "$APP"
echo "Release ready: build/SafetyCurtain.zip and build/SafetyCurtain-folder.zip"
