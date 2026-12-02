# Contributing

Deskset is maintained by volunteers. There is no commitment to respond, accept
changes, fix issues or maintain compatibility with particular macOS versions.

## Where to start

- Browse [good first issues](https://github.com/bilalucar/deskset/labels/good%20first%20issue)
  for small contributions. Comment on an issue to let others know you're working on it.
- [Help test a release](https://github.com/bilalucar/deskset/labels/help%20wanted)
  on your Mac. macOS version, processor type, and display count are useful even
  when everything works.
- Documentation and translation fixes are welcome. You can edit Markdown on
  GitHub and open a pull request without setting up Xcode.

## Bug reports

Check [open issues](https://github.com/bilalucar/deskset/issues), then use the
[issue forms](https://github.com/bilalucar/deskset/issues/new/choose) for bug
reports and feature ideas. Report vulnerabilities privately by following
[SECURITY.md](SECURITY.md).

Issues are public. Do not attach `layouts.json`, backups, `.deskset` exports,
system logs or screenshots that show personal information. Describe the setup
with example app and layout names instead. You may paste the output of "Copy
Diagnostic Info" after reviewing it.

## Changes

Fork the repository, make one focused change on a branch, and open a pull
request against `main`. Explain why the change is useful and how you checked it.
For larger features, start with an issue to discuss the design.

1. Set up the tools listed in [Build from source](README.md#build-from-source).
2. Read [Architecture](docs/ARCHITECTURE.md). Put logic that doesn't need AppKit
   in `DesksetCore` and add tests for it.
3. Add user-facing strings in both English and Turkish. Translation files live in
   [Resources](Resources).
4. For code changes, run the build and checks below. For documentation changes,
   check the links and preview the Markdown.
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
