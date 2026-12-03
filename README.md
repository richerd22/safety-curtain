# Safety Curtain

**Makes your desktop black while you're running a show in Resolume.** Free. macOS, Arena and Avenue 7.

You're doing a big show. Arena isn't fullscreen yet, or the output drops, or
something crashes — and suddenly the whole room is looking at your personal
wallpaper on the wall. Safety Curtain covers the desktop on every display with
black the moment Resolume opens, and keeps it black through quits, crashes and
restarts until the show is actually over.

- Opens with Resolume. Nothing to switch on.
- Stays black after Resolume closes or crashes (one hour by default).
- Comes back after a restart.
- **Curtain Up** ends it whenever you say the show is over.
- Black by default, or your own image (logo, test card).
- Costs nothing while you play: no threads, no timers, nothing per frame.

## Install

1. Quit Resolume.
2. Put the `Safety Curtain` folder in `Documents/Resolume Arena/Extra Effects/`
   (or `Resolume Avenue`).
3. Open Resolume. The desktop goes black.

## Guides

| If you want to… | Read |
| --- | --- |
| Use it, change settings, fix a problem | [User guide](docs/user-guide.md) |
| Understand how and why it's built this way | [How it works](docs/how-it-works.md) |
| Build, test, change or release it | [Developing](docs/developing.md) |

## Build from source

Needs only the Xcode command line tools.

```bash
./build.sh install
```

## Status

Tested on macOS 26 with Arena 7.29 on a single display, including crash,
relaunch and a simulated restart (`tools/test.sh`). Multi-display setups and a
real reboot still need field testing — reports welcome. Windows is not
supported yet.

MIT licence.
