# Safety Curtain

**Makes your desktop black while Resolume is open.** macOS, Arena and Avenue 7.

You're setting up a wall. Output drops, Arena isn't fullscreen yet, something
crashes — and the whole room is looking at your personal wallpaper. Safety
Curtain covers the desktop on every display with black for as long as Resolume
is running. Quit Resolume and your normal wallpaper is back.

## Install

1. Quit Resolume.
2. Put the `Safety Curtain` folder (containing `SafetyCurtain.bundle`) in
   `Documents/Resolume Arena/Extra Effects/` (or `Resolume Avenue`).
3. Open Resolume. The desktop is black.

Building from source needs only the Xcode command line tools:

```bash
./build.sh install
```

## Custom image instead of black

Put an image next to `SafetyCurtain.bundle`:

| File name | Result |
| --- | --- |
| `desktop.png` (or `.jpg`, `.jpeg`, `.heic`, `.tiff`) | scaled to fill each screen, cropped if needed |
| `desktop-fit.png` (etc.) | fitted inside each screen on black — good for logos |

It is read once when Resolume starts. Remove the file to go back to black.

## What it does and doesn't touch

- Covers the wallpaper only. Desktop icons stay visible and clickable; the Dock
  and menu bar are not covered.
- Sits at desktop level, under every app window and every Resolume output.
- Does not read or change display settings, outputs, or your wallpaper setting.
- No threads, timers or redraws — nothing running during a show.
- If Resolume crashes, the cover goes with it (wallpaper shows until relaunch).
- Screen-capture sources see the black desktop instead of the wallpaper.
- Adds a source called **Black Desktop** (plain black) to the sources list,
  because Resolume only loads plugins that are a source or effect. You never
  need to use it.

## Uninstall

Delete the `Safety Curtain` folder from Extra Effects.
