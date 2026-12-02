#!/bin/zsh
# Packages dist/Deskset.app into dist/Deskset-<version>.dmg with an
# Applications shortcut for drag-and-drop install.
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_NAME="${APP_NAME:-Deskset}"
APP_DIR="$PROJECT_DIR/dist/$APP_NAME.app"
[[ -d "$APP_DIR" ]] || { print -u2 "Build the app first: scripts/build-app.sh"; exit 1; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_DIR/Contents/Info.plist")"
DMG="$PROJECT_DIR/dist/$APP_NAME-$VERSION.dmg"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

ditto "$APP_DIR" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

rm -f "$DMG"
hdiutil create \
    -volname "$APP_NAME $VERSION" \
    -srcfolder "$STAGING" \
    -fs HFS+ \
    -format UDZO \
    -imagekey zlib-level=9 \
    -quiet \
    "$DMG"

if [[ -n "${SIGN_IDENTITY:-}" && "$SIGN_IDENTITY" != "-" ]]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi

print "✓ $DMG"
