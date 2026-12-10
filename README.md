<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Deskset icon">
</p>

<h1 align="center">Deskset — macOS Window Layout Manager</h1>

<p align="center">
  Save and restore window layouts across multiple displays and macOS Spaces with one shortcut.<br>
  A free, open source menu bar app for macOS 13 and later.
</p>

<p align="center">
  <a href="https://github.com/bilalucar/deskset/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="#install">Install</a> ·
  <a href="#use">Use</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="LICENSE">MIT License</a> ·
  <a href="docs/README.tr.md">Türkçe</a>
</p>

---

![Deskset layout manager showing a sample Coding layout across two macOS desktops](docs/images/layout-manager.png)

## What it does

Arrange your apps once, save the arrangement as a layout, and bring it back
whenever you need it.

- **Multiple displays and Spaces**: each app returns to its display and
  desktop (Space). Missing desktops are created when needed.
- **Relative window sizes**: positions are stored relative to the screen, so
  they adapt to different resolutions.
- **One shortcut per layout**: for example ⌃⌥⌘1 for "Coding" and ⌃⌥⌘2 for
  "Meetings".
- **Opens closed apps** before arranging them. You can turn this off per app.
- **Display matching**: a layout is not applied while a different number of
  displays is connected. "Apply layout for these displays" picks the one that
  fits, and Deskset can optionally do this when you plug in or unplug a monitor.
- **Undo**: put windows back for 30 minutes after applying a layout, on the
  same displays.
- **Import and export**: move layouts between Macs as `.deskset` files.
- **Automation**: open `deskset://apply?name=Coding`,
  `deskset://apply-matching` or `deskset://undo` from Shortcuts, Raycast,
  Alfred or a script.
- **Local data**: no account and no analytics. See [Privacy](PRIVACY.md).
- English and Turkish interface.

## Install

The universal DMG supports Apple silicon and Intel Macs. It is ad hoc signed
and has no Apple notarization.

1. Download `Deskset-<version>.dmg` from the
   [latest release](https://github.com/bilalucar/deskset/releases/latest).
2. Open the DMG, drag **Deskset** to **Applications**, and open it from there.
   If dragging fails, copy and paste the app into **Applications** in Finder.
3. Follow the welcome guide to allow **Accessibility** access.
4. In **System Settings → Desktop & Dock → Mission Control**:
   - turn **on** "Displays have separate Spaces" (log out and back in for it
     to take effect),
   - turn **off** "Automatically rearrange Spaces based on most recent use".

If Gatekeeper blocks the first launch, verify you downloaded the DMG from this
repository. macOS may then offer **Open Anyway** under **System Settings →
Privacy & Security**. See [Apple’s first-launch guide](https://support.apple.com/en-us/102445).

The release includes a SHA-256 file for checking the download. You can also
[build Deskset from source](#build-from-source).

## Use

1. Arrange your apps the way you like.
2. Menu bar icon → **Save Current Layout…** and give it a name.
3. Record a shortcut for it in **Manage Layouts…**.
4. Press the shortcut, or pick the layout from the menu, at any time.

In v1.0.0, the capture includes all detected apps. To keep a subset, open
the saved layout, then use **Apps → ⋯ → Remove from Layout** on each app
you want to exclude before applying it.

Example: put your editor on the main display and a browser on the second one,
save that as "Coding", and assign ⌃⌥⌘1.

### Apply a layout from Apple Shortcuts

1. Save a layout named **Coding** in Deskset.
2. Open the **Shortcuts** app and create a new shortcut.
3. Search for and add the **Open URL** action.
4. Enter `deskset://apply?name=Coding` in the URL field.
5. Click **Run** to apply the layout, or add the shortcut to the menu bar,
   Dock, or a keyboard shortcut from Shortcuts.

For a layout whose name contains spaces, percent-encode the name. For example,
**Coding with Spaces** uses:

```text
deskset://apply?name=Coding%20with%20Spaces
```

## Permissions and limitations

- **Accessibility** is required to move and resize other apps' windows and to
  add desktops through Mission Control.
- **Spaces support uses private macOS APIs** (SkyLight), because macOS has no
  public API for moving other apps between desktops. A macOS update can break
  it. If the required symbols are missing, Deskset arranges windows on their
  current desktops instead.
- **One window per app** is saved: the app's largest window.
- Some apps limit how their windows can be moved or resized.
- Deskset isn't on the Mac App Store because of its use of private APIs and
  control of other apps' windows.

## Build from source

Use full Xcode 16.4 or newer on a Mac that supports that Xcode version.
Deskset targets macOS 13 and later. The first build downloads Sparkle.

```sh
swift test                            # unit tests
ARCHS=native ./scripts/build-app.sh   # dist/Deskset.app for this Mac
./scripts/build-app.sh                # universal dist/Deskset.app
./scripts/make-dmg.sh                 # dist/Deskset-<version>.dmg
```

These builds are ad-hoc signed and not notarized. See
[Releasing](docs/RELEASING.md) for signing and notarization, and
[Architecture](docs/ARCHITECTURE.md) for how the app works.

## Support and contributing

Test a release, improve the docs or translations, or send a code change.
See [Contributing](CONTRIBUTING.md) and browse
[issues looking for help](https://github.com/bilalucar/deskset/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22).
Deskset is maintained by volunteers. See [Security](SECURITY.md) for private
vulnerability reporting.

See the [build and test results](https://github.com/bilalucar/deskset/actions) in GitHub Actions.

## License

Deskset is available under the [MIT License](LICENSE). Sparkle and its
components are covered by their own licenses. The build script copies the
license texts into the app's `Contents/Resources/Licenses` folder.
