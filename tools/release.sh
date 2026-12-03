#!/bin/bash
# Builds a signed, notarized release zip: build/SafetyCurtain-<version>.zip
#
#   SIGN_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=safety-curtain tools/release.sh
#
# One-time setup is described in docs/developing.md ("Release").
set -euo pipefail
cd "$(dirname "$0")/.."

: "${SIGN_ID:?Set SIGN_ID to your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to your notarytool keychain profile}"

./build.sh
VERSION=$(sed -n 's/^VERSION=//p' build.sh)
OUT="build/Safety Curtain"
ZIP="build/SafetyCurtain-$VERSION.zip"

for item in "$OUT/SafetyCurtain.bundle" "$OUT/Curtain Up.app" "$OUT/Curtain Down.app"; do
  codesign --verify --strict --deep "$item"
done

ditto -c -k --keepParent "$OUT" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait

# Staple the ticket so it works offline, then zip again with the stapled copies.
# (Stapling a plugin bundle can be refused; the online check still covers it.)
for item in "$OUT/Curtain Up.app" "$OUT/Curtain Down.app" "$OUT/SafetyCurtain.bundle"; do
  xcrun stapler staple "$item" || echo "note: could not staple $item"
done
mv "$ZIP" "build/notarized-upload.zip"
ditto -c -k --keepParent "$OUT" "$ZIP"

spctl --assess --type execute -v "$OUT/Curtain Up.app" || true
echo "Release ready: $ZIP"
