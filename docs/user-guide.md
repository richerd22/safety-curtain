# Safety Curtain — user guide

## What it does

Your wallpaper is yours. The holiday photo, the dog, the screenshot you forgot
was there. None of it belongs on a 12-metre LED wall, and it always picks the
worst possible moment to show up.

While you're running a show, Safety Curtain covers the desktop wallpaper on
every display with black (or an image you choose). Your real wallpaper setting
is never changed; the cover is just lifted when the show is over.

Only the wallpaper is covered. Desktop icons stay visible and clickable. The
Dock and menu bar are not covered.

## Install

1. Download `SafetyCurtain.zip`, unzip it, and open **Safety Curtain**.
2. Quit Resolume if it is open, then click **Install**.
3. Open Resolume.

The app finds Arena and Avenue and installs for whichever you have. macOS asks
once whether Safety Curtain may access your Documents folder; that is where
Resolume keeps its plugins, so say yes. You can keep the app anywhere, or delete
it after installing and download it again when you need it.

The first time Resolume starts with the plugin, macOS may show a "Background
Items Added" notice. That is the login item that brings the curtain back after
a restart (see [Settings](#settings) to turn it off).

### What the app does

| Button | What it does |
| --- | --- |
| **Install** / **Update** / **Reinstall** | puts the plugin in Resolume's Extra Effects folder. Your settings and image are kept |
| **Switched on** | untick to turn Safety Curtain off without removing it |
| **Curtain Up** | "the show is over" — lifts the curtain now |
| **Curtain Down** | drops the curtain by hand, without Resolume |
| **Settings…** | opens `settings.txt` |
| **Uninstall…** | removes everything (see [Uninstall](#uninstall)) |

### What gets installed

A `Safety Curtain` folder in `Documents/Resolume Arena/Extra Effects/` (and the
same for Avenue):

| Item | What it is |
| --- | --- |
| `SafetyCurtain.bundle` | the plugin Resolume loads |
| `Curtain Up.app` | the Curtain Up button as its own app |
| `Curtain Down.app` | the Curtain Down button as its own app |
| `settings.txt` | the settings |

The two small apps have no window and no Dock icon; they do their job and quit.
Drag them to the Dock if you want them one click away, or use Spotlight:
Cmd-Space, type "curtain".

### Install by hand

If you prefer not to run the app, download `SafetyCurtain-folder.zip` instead,
unzip it, and put the `Safety Curtain` folder in
`Documents/Resolume Arena/Extra Effects/` yourself. Everything works the same.

## Switch it off for a while

Open the Safety Curtain app and untick **Switched on**. The curtain lifts, and
Resolume opens with your normal desktop until you tick it again. Nothing is
removed.

The same switch is the `enabled` line in `settings.txt`.

## What happens when

| You do this | The desktop |
| --- | --- |
| Open Resolume | goes black |
| Quit Resolume | stays black for 60 minutes |
| Resolume crashes or you force-quit it | stays black for 60 minutes |
| Reopen Resolume | stays black, timer forgotten |
| Restart or log out while it's black | goes black again right after login |
| Open **Curtain Up** | back to normal, immediately |
| Open **Curtain Down** | goes black, even with Resolume closed |
| Nothing, for 60 minutes after Resolume closed | back to normal |

The 60 minutes are deliberate. Quitting and reopening Resolume during setup, or
a crash mid-show, should never flash your wallpaper at the room. If the hour
annoys you at home, that's what Curtain Up is for.

### Curtain Up and Curtain Down

- **Curtain Up** is the way to say "the show is actually over". It works at any
  time, including while Resolume is still open (the desktop shows normally
  until you use Curtain Down or reopen Resolume).
- **Curtain Down** is for the time before Resolume is open — for example while
  the wall is being plugged in. It holds for the longer of your two stay times,
  and Resolume takes over when you open it.

Both are buttons in the Safety Curtain app and also small apps of their own.
Spotlight is the fastest way to reach them: Cmd-Space, type "curtain".

## Settings

Click **Settings…** in the Safety Curtain app, or open `settings.txt` in the
`Safety Curtain` folder with any text editor.
Changes are read the next time Resolume starts.

| Setting | Default | Meaning |
| --- | --- | --- |
| `enabled` | `yes` | the master switch. `no` turns Safety Curtain off without uninstalling |
| `stay-minutes-after-quit` | `60` | minutes the desktop stays black after a normal quit. `0` = wallpaper returns the moment you quit |
| `stay-minutes-after-crash` | `60` | the same, after a crash or force quit |
| `survive-restart` | `yes` | bring the curtain back after a restart or logout. `no` removes the login item |

Some setups people use:

- **Only care about crashes:** `stay-minutes-after-quit = 0`.
- **Long festival day:** set both to `600`.
- **Nothing left running, ever:** `survive-restart = no`.

## Your own image instead of black

Put an image in the `Safety Curtain` folder:

| File name | Result |
| --- | --- |
| `desktop.png` (or `.jpg`, `.jpeg`, `.heic`, `.tiff`) | fills each screen, cropped if the shape differs |
| `desktop-fit.png` (etc.) | fitted inside each screen on black — good for a logo |

It is read when Resolume starts. Remove the file to go back to black. If the
file can't be read, you get plain black.

## Best case to worst case

| Situation | What the room sees |
| --- | --- |
| Normal night. Open Arena, play, quit, pack up. | Black the whole time, through teardown. Nobody ever learns what your wallpaper is. Use Curtain Up when you're done. |
| You quit and reopen Arena mid-setup. | Black throughout. |
| Arena crashes. | Black stays. The room sees nothing while you sort it out. macOS may show its own "quit unexpectedly" dialog on your main display; reopen Arena and carry on. |
| The machine is on its knees: CPU and GPU pinned, 1 fps. | You have bigger problems, and this isn't one of them. Black stays. The cover is a static window that is never redrawn, so it adds no load. Force-quit Arena if you need to; black stays. |
| The Mac restarts or loses power. | The macOS startup and login screens are Apple's and can't be covered. Once you log in, the desktop goes black again within a moment. |

For the last row, two things outside this plugin close the gap:

- Set the wall display's real wallpaper to plain black in System Settings →
  Wallpaper (each display has its own). Then even the instant before the
  curtain returns is black.
- Don't use the wall as your main display, so login and crash dialogs appear on
  your laptop screen.

## Will it interfere with my show?

It is built so it can't:

- The cover sits at desktop level, underneath every app window and every
  Resolume output, on every Space.
- It never reads or changes display settings, outputs, Advanced Output, or your
  wallpaper setting.
- The cover lives in a separate tiny process, not in Resolume. Inside Resolume
  the plugin runs once at startup and then does nothing.
- Clicks go straight through it.
- Other plugins are unaffected; it shares nothing with them.

Things you may notice:

- A source called **Black Desktop** appears in Resolume's sources. Resolume only
  loads plugins that are a source or an effect, so it has to be one. It's plain
  black; you never need to use it.
- A screen-capture source that captures the desktop sees black instead of your
  wallpaper.

## Troubleshooting

**The desktop doesn't go black.**
Open the Safety Curtain app: it shows whether the plugin is installed and
switched on. Then restart Resolume (plugins are only loaded at launch). If you downloaded an unsigned build, macOS
blocks it silently — see "Downloaded build won't load" below.

**The desktop is still black and I want it back.**
It's doing its job a little too well. Click **Curtain Up** in the Safety Curtain
app. Without the app, quit the `SafetyCurtainHelper` process in Activity Monitor.

**It went black again after I restarted.**
That's `survive-restart`. Use Curtain Up, or set it to `no`.

**Downloaded build won't load.**
Official releases are signed and notarized and need nothing. For an unsigned
build, clear the download flag once, then restart Resolume:

```bash
xattr -dr com.apple.quarantine ~/Documents/Resolume\ Arena/Extra\ Effects/Safety\ Curtain
```

**I plugged in a display and it isn't black.**
It should follow displays as they come and go. If one is missed, use Curtain
Up then Curtain Down, and please report it with your macOS and Resolume
versions.

## Uninstall

Quit Resolume, open the Safety Curtain app, and click **Uninstall…**.

That lifts the curtain, moves the plugin folder to the Trash (with your settings
and image, in case you want them back), and removes the login item and the
support folder. Nothing is left running. Then delete the app itself.

By hand, if you no longer have the app: open **Curtain Up**, quit Resolume,
delete the `Safety Curtain` folder from Extra Effects, and then remove the two
leftovers:

```bash
launchctl bootout gui/$(id -u)/fyi.cold.safetycurtain 2>/dev/null; mv ~/Library/LaunchAgents/fyi.cold.safetycurtain.plist ~/Library/Application\ Support/Safety\ Curtain ~/.Trash/
```

If you skip that last step nothing bad happens: the login item finds nothing to
do and exits at once.
