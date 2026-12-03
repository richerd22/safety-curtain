<img src="assets/safety-curtain.png" width="96" alt="">

# Safety Curtain

**Makes your desktop black while you're running a show in Resolume.** Free. macOS, Arena and Avenue 7.

**[curtain.cold.fyi](https://curtain.cold.fyi)**

You're mid-show. Arena hiccups, the output drops for a second, and suddenly the
whole club is staring at the family Christmas photo you were talked into. Or
your dog. Who is, to be clear, a very good dog. Just not the show they came for.

Safety Curtain fixes that, and only that. The moment Resolume opens, the desktop
on every display goes black. It stays black through quits, crashes and restarts,
until you say the show is over.

The other half of it: most VJs end up with a plain black desktop, and nobody
chose that. You shouldn't have to give up the dog, the kids or the wedding photo
for the job. Black when Resolume is open; yours the rest of the time.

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

1. Download [SafetyCurtain.zip](https://github.com/richerd22/safety-curtain/releases/latest/download/SafetyCurtain.zip), unzip it, and open **Safety Curtain**.
2. Quit Resolume, then click **Install**. macOS asks once for access to Documents.
3. Open Resolume. The desktop goes black. That's the whole tutorial.

The same app switches it off, updates it, and uninstalls it. If you would rather
copy a folder into Extra Effects yourself, the
[user guide](docs/user-guide.md#install-by-hand) covers that.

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

The site at `site/` is a single static page, published with GitHub Pages at
[curtain.cold.fyi](https://curtain.cold.fyi). `tools/og.html` is the source of its share image.

## Status

New, and honest about it. Tested on macOS 26 with Arena 7.29 on a single
display, including crash, relaunch and a simulated restart (`tools/test.sh`).
Multi-display rigs and a real reboot still need field testing, so try it at home
before you trust it at a show, and
[tell us how it went](https://github.com/richerd22/safety-curtain/issues/new/choose).
Windows is not supported yet.

Safety Curtain is an independent project, not affiliated with or endorsed by
Resolume.

MIT licence. Made because it only has to happen to you once.

Made with <3 in Boston by [Third Polar Arch](https://thirdpolararch.com).
