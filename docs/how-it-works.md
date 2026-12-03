# How Safety Curtain works, and why

This is for anyone who wants to understand the design before changing it. No
FFGL or macOS experience is assumed.

## The idea in one paragraph

Resolume loads every FFGL plugin in `Extra Effects` when it starts. Safety
Curtain is an FFGL plugin whose real job happens at that moment of loading: it
starts a tiny helper program, and the helper puts a black window on every
display, just above the wallpaper. Everything else is about making that
survive the things that go wrong at a show.

## The pieces

```
Resolume (Arena / Avenue)
└─ SafetyCurtain.bundle          src/Plugin.m     loaded at startup
     │  starts, and talks to over a socket
     ▼
   SafetyCurtainHelper           src/Helper.m     owns the black windows
     │  remembers the curtain in
     ▼
   ~/Library/Application Support/Safety Curtain/
       state                     until when the curtain stays down
       SafetyCurtainHelper       a copy, for the login item
       settings.txt, desktop.*   copies of your settings and image

   ~/Library/LaunchAgents/fyi.cold.safetycurtain.plist
       runs "SafetyCurtainHelper --login" after a restart

   Curtain Up.app / Curtain Down.app
       the same helper binary under another name

   Safety Curtain.app            src/App.m        installer and control panel
       carries the plugin folder inside itself and copies it into place
```

`src/Covers.h` is the window code, shared by the helper and the plugin.
`src/Common.h` holds the notification names and file paths shared by the helper
and the app.

## Why each decision was made

### Why a plugin at all?

Because "only when Resolume is open" then needs no setup: no app to remember to
start, no menu bar icon. If Resolume loads the plugin, the curtain drops.

Resolume only keeps plugins that are a source or an effect, so the plugin also
registers a do-nothing source, **Black Desktop**. The FFGL entry point
(`plugMain`) is written by hand in about 60 lines instead of using the FFGL SDK,
because the plugin needs almost none of it. The constants come from
[FFGL.h](https://github.com/resolume/ffgl).

### Why the plugin pins itself in memory

Resolume loads each plugin library, asks it what it is, and unloads it again.
The plugin schedules its work for a moment later, on the main thread. Without
pinning, that work ran after the code had been unloaded — and crashed Resolume
at launch. This really happened during development. The fix is one line: the
plugin re-opens its own library with `RTLD_NODELETE`, so it can never be
unloaded. If pinning fails, the plugin does nothing at all.

**Rule: never queue work from a plugin unless the image is pinned.**

### Why the windows live in a helper, not in Resolume

The first version put the black windows inside Resolume's process. That is
simple, but when Resolume crashes its windows die with it — exactly the moment
you need them. So the windows live in `SafetyCurtainHelper`, a separate process
that keeps running when Resolume doesn't.

It also means that inside Resolume the plugin does one thing, once: start the
helper. Nothing runs per frame, and no window, timer or thread of ours exists in
Resolume's process.

If the helper can't start, or dies while Resolume is running, the plugin falls
back to in-process windows (`SCStartCovers` in `Plugin.m`). You lose crash
survival but never the curtain.

### How the helper knows what happened to Resolume

The plugin and helper share a socket.

- Normal quit: the plugin sends one byte, `Q` (from both
  `NSApplicationWillTerminate` and `atexit`, because apps differ in which one
  they reach).
- Crash, force quit, kill: the socket simply closes with no `Q`.

The helper then holds the curtain for `stay-minutes-after-quit` or
`stay-minutes-after-crash`.

Details that matter for safety:

- The socket has `SO_NOSIGPIPE`, so a dead helper can never send Resolume a
  `SIGPIPE`.
- Both ends are close-on-exec and the helper is spawned with
  `POSIX_SPAWN_CLOEXEC_DEFAULT`, so no file descriptor leaks either way.
- The helper runs in its own session so it isn't taken down with Resolume.

### How it survives a restart

The helper writes one number to the `state` file:

| Content | Meaning |
| --- | --- |
| no file | curtain is up |
| `0` | Resolume is running |
| a timestamp | curtain stays down until then |

A login item (a per-user LaunchAgent) runs `SafetyCurtainHelper --login` after
every login. It reads `state`: no file → exit; expired → clean up and exit; `0`
→ the Mac went off mid-show, so hold for the crash time from now; otherwise hold
until the timestamp.

The login item runs a **copy** of the helper in Application Support, with copies
of the settings and image, because macOS privacy rules stop a login item from
freely reading `Documents`. The helper started by Resolume inherits Resolume's
access to `Documents`, so it refreshes those copies on every start
(`SyncSupport`).

### How several helpers avoid fighting

There can be more than one helper for a moment: one holding after a crash, and a
new one from a relaunched Resolume. They coordinate with distributed
notifications (`fyi.cold.safetycurtain.*`):

| Notification | Sent by | Effect |
| --- | --- | --- |
| `takeover` | any helper once its covers are up | a helper that is only holding exits |
| `lift` | Curtain Up | holding helpers exit; an attached helper hides its covers but stays alive |
| `drop` | Curtain Down | a lifted, attached helper shows its covers again |
| `query` / `attached` | Curtain Down | lets Curtain Down discover that Resolume's own helper already has it |

An attached helper never exits on its own, because the plugin would treat that
as "helper died" and put up fallback windows.

### How "switched off" works

`enabled = no` in `settings.txt` is read by the helper, not the plugin, to keep
file parsing out of Resolume. A helper that finds it exits at once with status
77. The plugin normally treats a dead helper as a failure and puts up fallback
windows; status 77 is the one case where it does nothing instead.

### Why there is an installer app

Copying a folder into `Documents/Resolume Arena/Extra Effects` is easy if you
already know Resolume's plugin folders, and a wall of instructions if you don't.
Uninstalling properly also means removing a login item and a support folder that
most people would never find. `Safety Curtain.app` does both, and is the only
part with a window. It runs only when you open it; nothing in it is involved
during a show. Every button also works as a command-line flag, which is how the
test script exercises it.

### Why the window is where it is

The cover is a borderless window at `kCGDesktopWindowLevel + 1`: above the
wallpaper, below desktop icons, and far below every normal window and every
Resolume output. It ignores the mouse, can't become key, joins all Spaces, and
is excluded from window cycling. It has a solid background (or one static
layer for the image), so the system composites it once and never asks for a
redraw. That is why it costs nothing under load.

Nothing ever changes the real wallpaper. Changing and restoring the wallpaper
setting was the obvious alternative and was rejected: a crash between "change"
and "restore" would leave the user's wallpaper wrong, and macOS's dynamic
wallpapers don't restore reliably.

## Known limits

- The macOS startup and login screens can't be covered by anything a user
  installs. After a restart the curtain returns only once you're logged in.
- The Dock, menu bar and system dialogs are not covered.
- Multi-display behaviour is written to follow displays as they change, but has
  only been exercised on one display so far.
- macOS only. See [Developing](developing.md#porting-to-windows) for Windows.
