# Developing Safety Curtain

Read [How it works](how-it-works.md) first; it explains the design this guide
assumes.

## What you need

- A Mac with the Xcode command line tools (`xcode-select --install`). Full Xcode
  is not needed.
- Resolume Arena or Avenue 7 to test against.

## Layout

| Path | What it is |
| --- | --- |
| `src/Plugin.m` | the FFGL plugin: starts the helper, minimal `plugMain` |
| `src/Helper.m` | the helper process, Curtain Up and Curtain Down |
| `src/Covers.h` | the cover windows, shared by both |
| `src/Common.h` | notification names and file paths shared by the helper and the app |
| `src/App.m` | Safety Curtain.app: install, switch off, uninstall, curtain buttons |
| `assets/` | icons (`tools/make-icons.swift` draws them) |
| `site/` | the landing page, one static HTML file, published by `.github/workflows/pages.yml` |
| `settings.txt` | default settings shipped to users |
| `build.sh` | builds the plugin folder `build/Safety Curtain/` and `build/Safety Curtain.app` |
| `tools/test.sh` | end-to-end test against a real Arena |
| `tools/list-covers.swift` | lists cover windows currently on screen |
| `tools/release.sh` | sign, notarize and zip a release |
| `docs/` | the guides |

It is plain Objective-C with no dependencies and no Xcode project, on purpose:
anyone can read all of it in one sitting and build it with one command.

## Build and install

```bash
./build.sh install
```

`./build.sh` alone builds without installing. `./build.sh install avenue`
targets Avenue. Installing keeps the user's `settings.txt` and image.

Resolume only loads plugins at launch, so restart it after every install.

## Test

```bash
tools/test.sh
```

This launches, quits and kills Arena about fifteen times (around ten minutes)
and checks twelve scenarios: clean quit, crash, relaunch takeover, helper
killed, hold expiry, stay-after-quit, Curtain Up/Down, the login item through
`launchd`, removing the login item, switched off, and the app's install and
uninstall. Quit Arena first. It restores your settings afterwards, and leaves
one `Safety Curtain` folder in the Trash from the uninstall check.

Always run it before a release. Then do the checks it can't:

- Look at the screen. The script counts windows; it can't see them.
- A second display: plug it in and out with Resolume open.
- A real restart while the curtain is down.
- A real composition with fullscreen output and third-party plugins loaded.

## Debugging

Resolume's log shows whether the plugin loaded:

```bash
grep -A1 "SafetyCurtain" ~/Library/Logs/Resolume\ Arena/Resolume\ Arena\ log.txt
```

See what is running and what the curtain state is:

```bash
pgrep -lx SafetyCurtainHelper; cat ~/Library/Application\ Support/Safety\ Curtain/state
```

List the cover windows:

```bash
swift tools/list-covers.swift
```

A crash inside Resolume leaves a report in `~/Library/Logs/DiagnosticReports`.
If the crashed thread's top frame has no image name, suspect code running from
an unloaded plugin (see "pins itself" in How it works).

The helper can be run by hand: `--down`, `--up` and `--login` work from a
terminal on the copy in Application Support.

## Rules for changes

These are what keep it safe at a show. Please hold new code to them.

1. **Nothing per frame.** No timers, polling, threads or redraws while Resolume
   runs. Work happens on an event (launch, quit, display change) and stops.
2. **As little as possible inside Resolume.** New behaviour goes in the helper.
   `Plugin.m` should only start the helper and say goodbye.
3. **Never let an exception or signal reach Resolume.** Wrap entry points in
   `@try`, keep the socket `SO_NOSIGPIPE`, keep the image pinned.
4. **Never change system state the user owns.** No wallpaper changes, no display
   settings, no Resolume preferences.
5. **Fail towards "curtain down, Resolume untouched".** If something can't be
   done, do less, silently.
6. **Run `tools/test.sh`** and add a scenario for anything new.

## Common changes

**Change the app.** `src/App.m`. Each button calls a plain function that returns
an error message or nil, and the same functions back the command-line flags, so
test new behaviour through a flag in `tools/test.sh`.

**Add a setting.** Add a line with a comment to `settings.txt`, read it with
`SettingMinutes` or `SettingBool` in `Helper.m`, document it in the user guide,
and cover it in `tools/test.sh` (the `settings` function there writes the file).

**Change how the cover looks.** `SCMakeCover` in `Covers.h`. Keep it a static
window: a background colour or one layer, nothing animated.

**Cover desktop icons too.** Raise the window level in `SCMakeCover` to
`kCGDesktopIconWindowLevel + 1`. Make it a setting; people drag files from the
desktop into Resolume.

**Support another host.** The plugin only acts when the host's bundle
identifier starts with `com.resolume.` (`SafetyCurtainLoad` in `Plugin.m`).

## Release

Users who download a build need it signed with a Developer ID and notarized by
Apple; otherwise macOS silently refuses to load it.

One-time setup, on the Mac that makes releases:

1. Create a **Developer ID Application** certificate at
   developer.apple.com → Certificates, and install it in the login keychain.
   Without Xcode you also need Apple's intermediate, `DeveloperIDG2CA.cer`,
   from apple.com/certificateauthority; until it is installed the certificate
   shows as "not trusted". Check with `security find-identity -v -p codesigning`.
2. Store notarization credentials in the keychain, using an App Store Connect
   API key (Users and Access → Integrations; the Issuer ID is shown on that page):

```bash
xcrun notarytool store-credentials safety-curtain --key ~/.appstoreconnect/AuthKey_KEYID.p8 --key-id KEYID --issuer ISSUER_ID
```

The `.p8` key and the certificate's private key are secrets. They stay on the
release Mac and never go in the repository or the release zip; a signed build
contains only the public certificate and the signature.

Then, for each release:

```bash
SIGN_ID="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=safety-curtain tools/release.sh
```

It builds, signs, notarizes and staples, and leaves two files to attach to a
GitHub release: `build/SafetyCurtain.zip` (the app) and
`build/SafetyCurtain-folder.zip` (the plugin folder, for installing by hand).
The site's Download button points at `releases/latest/download/SafetyCurtain.zip`,
so keep that file name.
Bump `VERSION` in `build.sh` first. macOS asks for your login password the
first time `codesign` uses the certificate; choose Always Allow.

Note that `spctl` reports the plugin bundle as "rejected (not an app)". That is
expected for a plugin; `xcrun stapler validate` is the check that matters.

Before publishing, install the zip on a second Mac (or a second user account)
the way a user would, and run through the user guide.

## Porting to Windows

Nothing here is shared with a Windows build except the design. A port would:

- Build an FFGL `.dll` with the same hand-written `plugMain`.
- Pin the DLL (`GetModuleHandleEx` with `GET_MODULE_HANDLE_EX_FLAG_PIN`) before
  doing anything, for the same reason as on macOS.
- Start a helper `.exe` with `CreateProcess` and watch Resolume with a process
  handle instead of a socket.
- Put a window behind the desktop icons. The usual technique is to parent a
  window to the `WorkerW` window that Explorer creates behind the icons.
- Use a `Run` registry key or a Startup shortcut for restart survival.

On Windows the desktop is drawn by Explorer, so test what happens when Explorer
restarts.
