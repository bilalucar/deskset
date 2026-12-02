#!/bin/zsh
# End-to-end release build: test → build → DMG → (notarize) → verify →
# (appcast) → checksum. Publishes nothing; see docs/RELEASING.md.
#
#   VERSION=1.1.0 BUILD_NUMBER=2 scripts/release.sh
#
# Optional:
#   SIGN_IDENTITY="Developer ID Application: …"  sign for distribution
#   NOTARY_PROFILE=deskset-notary                notarize + staple
#   APPCAST_DIR=path/to/site/updates             write Sparkle appcast there
#   DEVELOPER_DIR=…/Xcode.app/Contents/Developer use a specific Xcode
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
cd "$PROJECT_DIR"
: "${VERSION:?Set VERSION, e.g. VERSION=1.1.0}"
: "${BUILD_NUMBER:?Set BUILD_NUMBER (must increase every release)}"

# Same toolchain choice as build-app.sh, so tests and build match.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -version

DMG="dist/Deskset-$VERSION.dmg"
# A failed run must not leave an old checksum next to a new DMG.
rm -f "$DMG.sha256"

print "› Running tests…"
swift test
scripts/check-localizations.sh
scripts/check-format-specifiers.sh

VERSION="$VERSION" BUILD_NUMBER="$BUILD_NUMBER" scripts/build-app.sh
scripts/make-dmg.sh

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    scripts/notarize.sh "$DMG"
fi

print "› Verifying DMG…"
hdiutil verify -quiet "$DMG"
MOUNT_DIR="$(mktemp -d)"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$MOUNT_DIR" "$DMG"
trap 'hdiutil detach -quiet "$MOUNT_DIR" || hdiutil detach -quiet -force "$MOUNT_DIR"' EXIT
APP="$MOUNT_DIR/Deskset.app"
architectures="$(lipo -archs "$APP/Contents/MacOS/Deskset")"
if [[ " $architectures " != *" arm64 "* || " $architectures " != *" x86_64 "* ]]; then
    print -u2 "Expected arm64 and x86_64 in Deskset, found: $architectures"
    exit 1
fi
codesign --verify --deep --strict "$APP"
scripts/check-signing-identity.sh "$APP"
cmp LICENSE "$APP/Contents/Resources/Licenses/Deskset-LICENSE.txt"
cmp .build/artifacts/sparkle/Sparkle/LICENSE "$APP/Contents/Resources/Licenses/Sparkle-LICENSE.txt"

if [[ -n "${APPCAST_DIR:-}" ]]; then
    mkdir -p "$APPCAST_DIR"
    cp "$DMG" "$APPCAST_DIR/"
    .build/artifacts/sparkle/Sparkle/bin/generate_appcast "$APPCAST_DIR"
    print "✓ Appcast updated in $APPCAST_DIR"
fi

# Last, because signing and stapling change the DMG. Uses the bare file name
# so `shasum -c` works in any download folder.
(cd "${DMG:h}" && shasum -a 256 "${DMG:t}" > "${DMG:t}.sha256" && shasum -a 256 -c "${DMG:t}.sha256")
print "✓ Release $VERSION ($BUILD_NUMBER) ready: $DMG and $DMG.sha256"
