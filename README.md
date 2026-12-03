# Safety Curtain

**Makes your desktop black while you're running a show in Resolume.** Free. macOS, Arena and Avenue 7.

You're mid-show. Arena hiccups, the output drops for a second, and suddenly the
whole club is staring at the family Christmas photo you were talked into. Or
your dog. Who is, to be clear, a very good dog. Just not the show they came for.

Safety Curtain fixes that, and only that. The moment Resolume opens, the desktop
on every display goes black. It stays black through quits, crashes and restarts,
until you say the show is over.

- **Zero effort.** It opens with Resolume. There is nothing to switch on, so
  there is nothing to forget at 11:58pm.
- **Outlives a crash.** Arena can fall over; the curtain doesn't.
- **Outlives a restart.** Log back in and it's already black again.
- **Lingers on purpose.** Stays down for an hour after Resolume closes, because
  teardown is also not the time for the dog.
- **One way out.** Open **Curtain Up** when the show is actually over.
- **Black, or your logo.** Drop in an image if plain black isn't your brand.
- **Weighs nothing.** No threads, no timers, nothing per frame. Your fps will
  never know it's there.

## Install

1. Quit Resolume.
2. Put the `Safety Curtain` folder in `Documents/Resolume Arena/Extra Effects/`
   (or `Resolume Avenue`).
3. Open Resolume. The desktop goes black. That's the whole tutorial.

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
real reboot still need field testing, so if you run it on a real wall, tell us
how it went. Windows is not supported yet.

MIT licence. Made because it only has to happen to you once.
