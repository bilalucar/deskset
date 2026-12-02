# Releasing

Publishing is manual. CI and the scripts build and verify files; they never
create tags or GitHub Releases.

## Requirements

Use full Xcode 16.4 or newer on a supported Mac. CI is configured to use
Xcode 16.4 on `macos-15`.

The scripts use `/Applications/Xcode.app` by default. To use another copy:

```sh
export DEVELOPER_DIR=/Applications/Xcode_16.4.app/Contents/Developer
```

## Source-first release (no notarized build)

Until a Developer ID signed and notarized DMG exists, publish source only: a
tag and release notes that point to the build instructions in the
[README](../README.md#install). Don't attach an ad-hoc DMG. The DMG that CI
uploads is for checking the build, not for distribution.

Run the release script anyway to check the tree:

```sh
VERSION=1.0.0 BUILD_NUMBER=1 scripts/release.sh
```

This runs the tests and both localization checks, builds a universal ad-hoc
signed app, and creates `dist/Deskset-1.0.0.dmg` and
`dist/Deskset-1.0.0.dmg.sha256`. It also mounts the DMG to check the app's
architectures, signature, designated requirement and license texts.

The DMG is not notarized, so Gatekeeper may block downloaded copies. Refer
users to
[Apple's Gatekeeper guidance](https://support.apple.com/en-us/102445).

Ad-hoc builds pin the designated requirement to the bundle identifier
(`scripts/check-signing-identity.sh` verifies it). This is meant to help macOS
recognize an updated build as the same app, but macOS decides whether the
Accessibility permission carries over. Test it for each release, and tell users
they may need to grant it again.

## Optional: Developer ID and notarization

This needs a paid Apple Developer Program membership.

1. In Xcode → Settings → Accounts, create a **Developer ID Application**
   certificate. Find its name with `security find-identity -v -p codesigning`.
2. Store notarization credentials once:
   ```sh
   xcrun notarytool store-credentials deskset-notary \
     --apple-id you@example.com --team-id TEAMID --password <app-specific-password>
   ```
3. Release:
   ```sh
   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
   NOTARY_PROFILE=deskset-notary \
   VERSION=1.0.0 BUILD_NUMBER=1 scripts/release.sh
   ```

Set both variables: notarization needs a Developer ID signature. The checksum is
written after stapling, because stapling changes the DMG. Keep signing
credentials on your Mac; CI doesn't need them.

> Switching from ad-hoc to Developer ID changes the code signature, so users
> may need to grant Accessibility again after that update.

## DMG smoke checks

Put the DMG and its `.sha256` file in the same folder, then run:

```sh
shasum -a 256 -c Deskset-1.0.0.dmg.sha256
hdiutil verify Deskset-1.0.0.dmg
```

For a notarized DMG, also run:

```sh
xcrun stapler validate Deskset-1.0.0.dmg
spctl --assess --type open --context context:primary-signature -v Deskset-1.0.0.dmg
```

Then, on a clean user account:

1. Download the DMG with a browser, so that macOS quarantines it like a
   user's download.
2. Drag Deskset to Applications and open it. Note what Gatekeeper shows.
3. Grant Accessibility, then try onboarding, save, apply, undo and a shortcut.
4. Install over the previous version and note whether Accessibility still works.

Record the macOS version, the Mac's architecture, the Xcode version and the
results in the release notes. Only list what you actually tested.

## Publishing manually

1. Create a **draft** GitHub Release for the tag that matches `CHANGELOG.md`.
2. For a notarized release, attach the DMG and its `.sha256` file. For a
   source-first release, attach neither.
3. Download the attached files from the draft and repeat the checksum check.
4. Review the notes, then publish by hand.

## Enabling automatic updates (Sparkle)

Sparkle is compiled in but stays dormant until `Resources/Info.plist`
has both `SUFeedURL` and `SUPublicEDKey`.

1. Generate a key pair once (the private key goes to your login Keychain;
   back it up):
   ```sh
   .build/artifacts/sparkle/Sparkle/bin/generate_keys
   ```
2. Put the printed public key in `SUPublicEDKey`, and the URL where you'll
   host `appcast.xml` in `SUFeedURL` (HTTPS, e.g. GitHub Pages).
3. Release with `APPCAST_DIR=path/to/site/updates` so `generate_appcast`
   signs the DMG and writes the appcast. Upload that folder.

Only enable this for Developer ID builds: Gatekeeper blocks ad-hoc updates
downloaded by Sparkle.

## Donation and website links

Fill `DesksetDonationURL` and `DesksetWebsiteURL` in `Resources/Info.plist`.
Empty values hide the "Buy Me a Coffee" and "Website" buttons.

## Homebrew

After the first notarized release, a cask can be submitted to
`homebrew/cask` (template in `docs/homebrew/deskset.rb`).

## Renaming the app

The name lives in `Resources/Info.plist` (`CFBundleName`,
`CFBundleDisplayName`), both `InfoPlist.strings`, and `APP_NAME` in the
scripts. The bundle identifier (`io.github.deskset`) should stay the same
after the first public release, because macOS ties permissions and settings
to it.

## Checklist

- [ ] `CHANGELOG.md` updated
- [ ] Bumped `BUILD_NUMBER` (must always increase)
- [ ] CI passes on the commit being released
- [ ] `scripts/release.sh` passes from a clean checkout (tests, both
      localization checks, DMG verification); Xcode version noted
- [ ] If publishing a DMG: it is notarized and passed the smoke checks above
- [ ] Draft release reviewed and published manually
