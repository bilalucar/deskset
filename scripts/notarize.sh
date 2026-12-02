#!/bin/zsh
# Notarizes and staples a Developer ID signed DMG.
#
# One-time setup (needs an Apple Developer account):
#   xcrun notarytool store-credentials deskset-notary \
#       --apple-id you@example.com --team-id TEAMID --password <app-specific-password>
#
# Usage: NOTARY_PROFILE=deskset-notary scripts/notarize.sh dist/Deskset-1.0.0.dmg
set -euo pipefail

DMG="${1:?Usage: scripts/notarize.sh path/to.dmg}"
PROFILE="${NOTARY_PROFILE:-deskset-notary}"

if codesign -dv "$DMG" 2>&1 | grep -q "Signature=adhoc"; then
    print -u2 "The DMG is ad-hoc signed. Build with SIGN_IDENTITY=\"Developer ID Application: …\" first."
    exit 1
fi

print "› Submitting to Apple notary service…"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
print "› Stapling ticket…"
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"
print "✓ Notarized: $DMG"
