# Privacy Policy

_Last updated: 2026-12-02_

Deskset has no account, analytics, crash reporting or tracking. It does not
send your layouts anywhere.

## Data stored on your Mac

- **Layouts** are stored in
  `~/Library/Application Support/Deskset/layouts.json`. They contain layout
  names, app names and bundle identifiers, display names, identifiers and
  sizes, desktop numbers, window positions and sizes, shortcuts and dates.
  Window titles and contents are not stored.
- **Backups** of that file, up to ten, are kept in the `Backups` folder next to
  it. If the layouts file can't be read, it is moved aside in the same folder
  and kept until you delete it.
- **Preferences**, such as the shortcut for matching layouts, are stored in
  macOS user defaults.
- **Undo information** is kept in memory and is not saved to disk.
- **Logs** are written to the macOS unified log on your Mac. They can include
  layout names, app names, shortcuts and error details. Deskset does not send
  them.

Files in your Library folder may also be included in backups you set up, such
as Time Machine.

## Exports

A `.deskset` file is created only when you export layouts, at the location you
choose. It contains the same layout details listed above and is not encrypted.
Review it before sharing it.

## Diagnostic info

"Copy Diagnostic Info" in Settings places a text report on your clipboard.
Deskset does not send it. Other apps, clipboard managers and Universal
Clipboard may be able to access the clipboard.

The report contains the time, app and macOS versions, processor architecture,
permission and Mission Control status, whether the private Spaces API is
available, the number, sizes and scale of connected displays, the number of
backups, and counts, shortcut status and display fit for each layout. It
contains no layout names, app names or display identifiers.

## Network access

The default source build has no update feed configured, so Deskset makes no
update requests.

A build that sets both a Sparkle feed URL and a public key enables update
checks. In the current configuration, automatic checks are on by default in
such a build, and you can turn them off in Settings. Checking for or
downloading an update contacts the configured server, which can see your IP
address and standard request details such as the app version. Sparkle's
optional system profiling is not enabled.

Links you choose to open are handled by your browser and are subject to the
privacy practices of the site you visit. Building from source downloads
dependencies through Swift Package Manager.

## Accessibility permission

Deskset uses Accessibility access to find, move, resize and unminimize other
apps' windows, and to add desktops through Mission Control. Window positions
and sizes are read from the macOS window server when you save a layout.

Spaces support uses private SkyLight functions on your Mac to read desktop
information and move apps between desktops. These functions can change or stop
working after a macOS update. If required functions are missing, Deskset
arranges windows on their current desktops.

## Sharing information in issues

Do not attach layout files, backups, exports or system logs to public issues.
See [Contributing](CONTRIBUTING.md).
