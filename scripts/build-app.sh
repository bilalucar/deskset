#!/bin/zsh
# Builds dist/Deskset.app.
#
#   ./scripts/build-app.sh                 # universal, ad-hoc signed (no Apple account needed)
#   ARCHS=native ./scripts/build-app.sh    # faster local build for this Mac only
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" ./scripts/build-app.sh
#
# Ad-hoc builds use a fixed designated requirement across builds.
# Developer ID builds are signed with
# the hardened runtime and are ready for scripts/notarize.sh.
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_NAME="${APP_NAME:-Deskset}"
EXECUTABLE="Deskset"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PROJECT_DIR/Resources/Info.plist")"
APP_DIR="$PROJECT_DIR/dist/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
CACHE_DIR="$PROJECT_DIR/.build/local-cache"
ARCHS="${ARCHS:-universal}"
CONFIGURATION="${CONFIGURATION:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

export CLANG_MODULE_CACHE_PATH="$CACHE_DIR/clang"
export SWIFTPM_MODULECACHE_OVERRIDE="$CACHE_DIR/swiftpm"
export XDG_CACHE_HOME="$CACHE_DIR/xdg"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFTPM_MODULECACHE_OVERRIDE" "$XDG_CACHE_HOME"

cd "$PROJECT_DIR"

build_flags=(-c "$CONFIGURATION" --disable-sandbox)
if [[ "$ARCHS" == "universal" ]]; then
    build_flags+=(--arch arm64 --arch x86_64)
fi

print "› Building ($CONFIGURATION, $ARCHS)…"
swift build "${build_flags[@]}"
BIN_DIR="$(swift build "${build_flags[@]}" --show-bin-path)"

print "› Assembling $APP_NAME.app…"
rm -rf "$APP_DIR"
mkdir -p "$CONTENTS_DIR/MacOS" "$CONTENTS_DIR/Resources" "$CONTENTS_DIR/Frameworks"
cp "$BIN_DIR/$EXECUTABLE" "$CONTENTS_DIR/MacOS/$EXECUTABLE"
cp "$PROJECT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$PROJECT_DIR/Resources/AppIcon.icns" "$CONTENTS_DIR/Resources/AppIcon.icns"
for lproj in "$PROJECT_DIR"/Resources/*.lproj; do
    cp -R "$lproj" "$CONTENTS_DIR/Resources/"
done
# Compile .strings to binary plists like Xcode does.
find "$CONTENTS_DIR/Resources" -name '*.strings' -o -name '*.stringsdict' | while read -r file; do
    plutil -convert binary1 "$file"
done
ditto "$BIN_DIR/Sparkle.framework" "$CONTENTS_DIR/Frameworks/Sparkle.framework"
# Ship license texts. Sparkle's comes from the resolved artifact, so it always
# matches the bundled version; a missing file fails the build.
mkdir -p "$CONTENTS_DIR/Resources/Licenses"
cp "$PROJECT_DIR/LICENSE" "$CONTENTS_DIR/Resources/Licenses/Deskset-LICENSE.txt"
cp "$PROJECT_DIR/.build/artifacts/sparkle/Sparkle/LICENSE" \
    "$CONTENTS_DIR/Resources/Licenses/Sparkle-LICENSE.txt"
# Drop rpaths pointing into the build machine's toolchain.
otool -l "$CONTENTS_DIR/MacOS/$EXECUTABLE" | awk '/LC_RPATH/{getline; getline; print $2}' | sort -u | while read -r rpath; do
    if [[ "$rpath" == /Applications/* || "$rpath" == *.xctoolchain* || "$rpath" == "$PROJECT_DIR"/* ]]; then
        install_name_tool -delete_rpath "$rpath" "$CONTENTS_DIR/MacOS/$EXECUTABLE" 2>/dev/null || true
    fi
done
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

if [[ -n "${VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$CONTENTS_DIR/Info.plist"
fi
if [[ -n "${BUILD_NUMBER:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS_DIR/Info.plist"
fi

print "› Signing ($([[ "$SIGN_IDENTITY" == "-" ]] && print ad-hoc || print "$SIGN_IDENTITY"))…"
sign_flags=(--force --timestamp=none)
if [[ "$SIGN_IDENTITY" != "-" ]]; then
    sign_flags=(--force --timestamp --options runtime)
fi

# Sign inside-out: Sparkle's helpers, the framework, then the app.
SPARKLE="$CONTENTS_DIR/Frameworks/Sparkle.framework/Versions/B"
for item in \
    "$SPARKLE/XPCServices/Installer.xpc" \
    "$SPARKLE/XPCServices/Downloader.xpc" \
    "$SPARKLE/Autoupdate" \
    "$SPARKLE/Updater.app"; do
    [[ -e "$item" ]] && codesign "${sign_flags[@]}" --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$item"
done
codesign "${sign_flags[@]}" --sign "$SIGN_IDENTITY" "$CONTENTS_DIR/Frameworks/Sparkle.framework"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign "${sign_flags[@]}" --sign - \
        --requirements "=designated => identifier \"$BUNDLE_ID\"" \
        "$APP_DIR"
else
    codesign "${sign_flags[@]}" --sign "$SIGN_IDENTITY" \
        --entitlements "$PROJECT_DIR/Resources/Deskset.entitlements" \
        "$APP_DIR"
fi

codesign --verify --deep --strict "$APP_DIR"
print "✓ Ready: $APP_DIR"
