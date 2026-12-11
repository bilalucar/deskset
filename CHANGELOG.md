# Changelog

## Unreleased

- Choose which apps to save in a layout. The preview updates as you change
  the selection, including when saving your first layout during onboarding.
- Undo restores windows belonging to the apps in the applied layout.
- Replace with Open Windows keeps the layout's apps: the open ones start
  checked, other open apps can be added, and apps that aren't open keep
  their saved position.

## 1.0.0 (2026-12-02)

First public release as **Deskset**.

- Source distribution under the MIT License, with English and Turkish build
  instructions and privacy and contribution policies.
- CI checks the universal app bundle, signatures and third-party notices
  in the DMG. Release builds include a SHA-256 checksum file.

- Save any number of layouts covering every display and desktop.
- One global shortcut per layout, recorded in the app.
- One main window in the style of System Settings: saved layouts and the
  settings panes (General, Displays, Data & Backups, Permissions, Updates,
  About) share a searchable sidebar, a layout's Apply and ⋯ actions sit in
  the toolbar, and the window reopens where you left it. Settings… (⌘,)
  and About open the same window on their pane.
- Live preview of each display and desktop in a layout.
- First-run guide for Accessibility and Mission Control settings.
- Settings: open at login, permissions status, automation URL.
- Import/export `.deskset` files; double-click to import.
- `deskset://apply?name=…` URL scheme for automation.
- Layouts remember the displays they were saved with and are not applied
  while a different number of displays is connected; the menu greys them
  out.
- "Apply layout for these displays" (menu, optional global shortcut,
  `deskset://apply-matching`) picks the layout saved with the same
  monitors, or else the same display arrangement.
- Optional: apply the matching layout automatically when a monitor is
  connected or disconnected, once the displays have settled
  (Settings → Displays).
- "Undo “<layout>”" (menu, success message, `deskset://undo`) puts windows
  back where they were before the last apply, for 30 minutes and only on
  the same displays. The snapshot stays in memory and is never saved.
- Desktops beyond the second are created automatically when needed, once
  per display; applying a layout again never adds more.
- Edit the apps in a saved layout: remove apps you don't want, or set an
  app to be arranged only when it is already running instead of opening it.
- Apps that are running without a window are asked to reopen one.
- Waits for slow-launching apps before arranging their windows.
- Falls back to arranging windows in place if a future macOS removes
  desktop control.
- Automatic backups of the layouts file before changes (newest 10, at most
  one every 10 minutes); restore one from Settings → Data & Backups. A
  restore backs
  up the current layouts first, so it can be undone.
- "Copy Diagnostic Info" in Settings puts a plain-text report (versions,
  permissions, display sizes, layout counts; no layout or app names) on
  the clipboard for support requests.
- English and Turkish localization.
- Migrates layouts from the pre-release "Çalışma Düzeni" builds.
