#!/bin/zsh

set -euo pipefail

APP_PATH="${1:-/Applications/Deskset.app}"
EXPECTED_IDENTIFIER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "${0:A:h:h}/Resources/Info.plist")"
REQUIREMENT="$(codesign -d -r- "$APP_PATH" 2>&1)"

if [[ "$REQUIREMENT" == *'designated => cdhash'* ]]; then
    print -u2 "FAIL: Signature is bound to the build hash; Accessibility permission would be lost on update."
    print -u2 "$REQUIREMENT"
    exit 1
fi

if [[ "$REQUIREMENT" != *"identifier \"$EXPECTED_IDENTIFIER\""* ]]; then
    print -u2 "FAIL: Bundle identifier missing from the designated requirement."
    print -u2 "$REQUIREMENT"
    exit 1
fi

print "PASS: Designated requirement is stable across updates."
