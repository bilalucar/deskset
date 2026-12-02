# Architecture

```
Sources/
  DesksetCore/        Pure Swift, no AppKit. Unit tested.
    SavedWorkspaceLayout   Layout model (apps, displays, desktops, frames, shortcut)
    SavedLayoutStore       JSON persistence, validation, migration, import/export,
                           rolling backups (Backups/, newest 10, ≤1 per 10 min)
    DiagnosticReport       Privacy-safe support report (counts, no names/IDs)
    LayoutTransfer         .deskset file format
    KeyCombo               Shortcut model (Carbon key codes/modifiers)
    OnboardingFlow         Which first-run steps to show
    SystemRequirements     Mission Control preference rules
    MainWindowSelection    Main window sidebar: destinations, routes, restore
                           and fallback rules, search filtering
    AutomationURL          The deskset:// URLs listed in Settings → General
  Deskset/
    App/                   AppDelegate, AppModel (state), status menu, hot keys,
                           windows, login item, Sparkle, localization helper
    Engine/                Talks to macOS
      LayoutCaptureService   Reads windows (CGWindowList) + their Spaces
      LayoutApplier          Orchestrates a restore
      SpaceController        Assigns apps to Spaces and switches Spaces
      MissionControlController  Creates desktops via Mission Control's AX tree
      SkyLightSpaces         dlsym wrappers over private SkyLight symbols
      AXWindows              Accessibility window helpers
    UI/                    SwiftUI views (see “Main window” below)
Resources/                 Info.plist, icon, en/tr strings, entitlements
scripts/                   build, DMG, notarize, release, checks
```

## Main window

Layouts and settings share one window, laid out like System Settings
(`MainWindowView`, a `NavigationSplitView`):

- Sidebar: a search field, the **Layouts** section (one row per saved
  layout; drag to reorder, context menu, “Save Current Layout…” at the
  bottom) and the **Settings** section (General, Displays, Data & Backups,
  Permissions, Updates, About; each with a white symbol on a coloured tile).
- Detail: `LayoutDetailView` for a layout, or `SettingsPaneView` (a grouped
  `Form` per pane, in `SettingsView.swift`) for a settings pane. The
  permission and result banners sit above either.
- Toolbar: the window has a unified `NSToolbar`; on macOS 14+ the hosting
  controller bridges SwiftUI `.toolbar` items into it, so a layout's Apply
  and ⋯ menu live in the title bar. macOS 13 can't bridge them, so there the
  same buttons sit in the layout's header. The window title follows the
  selection.

What the sidebar selects is decided in DesksetCore (`SidebarSelection`,
unit tested): `WindowPresenter.show(_ route:)` maps “Settings…”/⌘,/
`deskset://settings` to General, `deskset://about` to About, “Manage
Layouts…”/`deskset://open` to the selected layout, and reopening the app to
whatever was shown last. `MainWindowState` keeps the selection in user
defaults (`mainWindowSelection`) and falls back to the selected or first
layout (or General when there are none) when a remembered layout was
deleted. Search matches layout names, app names and each pane's title and
keywords, ignoring case and accents (“iletisim” finds “İletişim”).

The first-run guide (`OnboardingView`) stays a separate window.

Debug builds can snapshot any destination without URL routing:
`Deskset -debugShow manager -debugSelect data -debugSnapshotDir /tmp/shots`
(`-debugSelect` takes a pane name or `layout:<index>`; `-debugSearch`,
`-AppleLanguages "(tr)"` and `-AppleInterfaceStyle Dark` also work).

## Applying a layout

1. Drop apps marked `launchIfNeeded == false` that aren't running
   (`skippingApplicationsNotToLaunch`). Launch the other apps that aren't
   running; poll until each has a window (≤10 s).
2. For each app: make sure its display has enough desktops (Mission Control's
   "+" button via Accessibility), then `SLSProcessAssignToSpace` and poll until
   WindowServer confirms.
3. For each display/desktop group: activate an app on that desktop, wait until
   it's the current Space, then set every window's position and size via AX.
4. Re-activate the desktops that were visible when the layout was saved.

Every step reports a typed `LayoutProblem`; the UI shows them localized.

## Private API

`SkyLightSpaces` resolves symbols at runtime with `dlsym`. If any is missing
(`isAvailable == false`) the applier skips desktop moves and only arranges
windows on their current desktop, so a macOS update degrades the app
instead of crashing it.

## Why SwiftPM instead of an Xcode project

The app is built by `scripts/build-app.sh`, which assembles the bundle by hand.
SwiftPM resource bundles are deliberately avoided (their lookup path breaks
code signing inside an `.app`). Localized strings and the icon are copied into
`Contents/Resources` directly and read through `Bundle.main`.

## Localization

All user-facing strings go through `L("key", args…)`. Add keys to both
`Resources/en.lproj/Localizable.strings` and `Resources/tr.lproj/…`, plus a
plural rule in `en.lproj/Localizable.stringsdict` when a count is involved.
`scripts/check-localizations.sh` fails if any key is missing.
