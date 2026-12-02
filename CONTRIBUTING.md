# Contributing

Deskset is maintained by volunteers. There is no commitment to respond, accept
changes, fix issues or maintain compatibility with particular macOS versions.

## Bug reports

Use the bug report template for ordinary, reproducible bugs. Do not report
vulnerabilities in public issues; read [SECURITY.md](SECURITY.md) first.

Issues are public. Do not attach `layouts.json`, backups, `.deskset` exports,
system logs or screenshots that show personal information. Describe the setup
with example app and layout names instead. You may paste the output of "Copy
Diagnostic Info" after reviewing it.

## Changes

Keep pull requests small and explain what they change and why.

1. Set up the tools listed in [Build from source](README.md#build-from-source).
2. Read [Architecture](docs/ARCHITECTURE.md). Put logic that doesn't need AppKit
   in `DesksetCore` and add tests for it.
3. Add user-facing strings in both English and Turkish.
4. Run the checks:
   ```sh
   swift test
   scripts/check-localizations.sh
   scripts/check-format-specifiers.sh
   ARCHS=native scripts/build-app.sh
   ```
5. For changes to window or Spaces behavior, state the macOS version and
   display setup you tested.

Do not commit credentials, signing material, real layouts or build output.
Only submit work you have the right to contribute under the
[MIT License](LICENSE).
