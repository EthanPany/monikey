#!/bin/zsh
# Optional: re-signs a built app with a Developer ID identity, notarizes it if notary credentials
# are set, and rewrites the zip. The release workflow only calls this when signing secrets exist.
#
# usage: scripts/sign-and-notarize.sh <path/to/App.app> <output.zip>
# env:   SIGNING_IDENTITY   e.g. "Developer ID Application: Name (TEAMID)", in an unlocked keychain
#        NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID   optional App Store Connect API key for notarytool
set -euo pipefail
cd "$(dirname "$0")/.."
APP=$1
ZIP=$2
: "${SIGNING_IDENTITY:?SIGNING_IDENTITY is not set}"
sign() { codesign --force --timestamp --options runtime --sign "$SIGNING_IDENTITY" "$@"; }

# Inside out: framework, extension (keeps its sandbox entitlement), then the app.
for f in "$APP"/Contents/Frameworks/*.framework; do sign "$f"; done
for x in "$APP"/Contents/PlugIns/*.appex; do sign --entitlements Sources/Controls/Controls.entitlements "$x"; done
sign "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

if [[ -n "${NOTARY_KEY_PATH:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER_ID:-}" ]]; then
  xcrun notarytool submit "$ZIP" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  spctl --assess --type execute --verbose "$APP"
else
  echo "Notary credentials not set: signed but not notarized."
fi
shasum -a 256 "$ZIP"
