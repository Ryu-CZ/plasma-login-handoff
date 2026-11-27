# Plasma login wallpaper handoff

Sign in without a black frame. KWin draws the desktop wallpaper from its first
frame, the startup splash shows the same picture, and KWin keeps the closed
splash on screen until the desktop has presented a new frame.

## Where it fits

Four projects each own one handoff of the screen. The goal is that the
screen never shows black between them.

```mermaid
flowchart LR
    A["Desktop session"] -- "log out" --> B["Login screen<br/>(greeter)"]
    B -- "sign in" --> C["Session start<br/>(splash → desktop)"]
    C --> A
    A -- "lock (Meta+L)" --> D["Lock screen"]
    D -- "unlock" --> A

    classDef lock fill:#dbeafe,stroke:#2563eb
    classDef login fill:#dcfce7,stroke:#16a34a
    classDef logout fill:#fef3c7,stroke:#d97706
    class D lock
    class C login
    class B logout
```

| Handoff | Project |
|---|---|
| Desktop ⇄ lock screen (blue) | plasma-lock-handoff |
| Sign-in → desktop (green) | **plasma-login-handoff** (this repo) |
| Logout → login screen (amber) | plasma-logout-handoff |
| Building, testing and installing the session patches (lock, login); rollback. The logout holder is only checked | plasma-handoff-maintenance |

## The pieces

```mermaid
flowchart LR
    IMG["Desktop wallpaper picture<br/>(a copy for KWin, a copy in the splash theme)"]
    subgraph kwin["KWin (patched)"]
        BACK["Startup wallpaper<br/>drawn beneath all windows<br/>KWIN_LOGIN_VM_WALLPAPER"]
        HOLD["Splash hold<br/>keeps the closed splash painted"]
    end
    SPLASH["KSplash<br/>theme org.local.wallpaperhandoff"]
    subgraph shell["plasmashell (patched)"]
        DESK["Desktop windows<br/>with wallpaper"]
        WATCH["Paint watcher<br/>waits for the painted wallpaper"]
    end

    IMG --> BACK
    IMG --> SPLASH
    DESK --> WATCH
    WATCH -- "D-Bus: stage 'desktop'" --> SPLASH
    SPLASH -- "window closes" --> HOLD
    DESK -- "next buffer commit" --> HOLD
```

- **KWin's first frame is the wallpaper**, centered and cropped to fill. KWin
  drops this image after 10 seconds, or as soon as a lock starts.
- **The splash is only the wallpaper**: no logo, spinner or animation.
- **plasmashell says "desktop" late, and once.** It waits until every desktop
  wallpaper has loaded and two more frames were swapped (5 s limit).
- **The hold is a safety net.** It waits for each desktop window that exists
  when the splash closes to commit a buffer (also released by a lock, or after
  5 s). It does not look at what is in the buffer, and does nothing if no
  desktop window exists yet.
- If KWin cannot load the image (it accepts up to 4096×4096), there is no
  startup wallpaper and no splash hold.

**The cause fixed in plasmashell:** at logout the outputs disappear, and
plasmashell sent "desktop" again with no splash running. D-Bus queued that call
for up to 60 s, so a quick next sign-in received it and closed its splash before
the new desktop was painted. Details:
[physical/README.md](physical/README.md#still-dark-at-1839-a-stale-desktop-stage-from-the-previous-session).

## Timeline

```mermaid
sequenceDiagram
    autonumber
    participant G as Login screen
    participant K as KWin
    participant Q as KSplash
    participant S as plasmashell

    G->>K: sign in, session starts KWin
    K->>K: first frame: startup wallpaper
    Note right of K: no journal line for this step
    Q->>K: session starts KSplash, same picture
    Note right of Q: journal: "Loading QUrl(...org.local.wallpaperhandoff...)"
    S->>K: desktop window maps, still black, under the splash
    S->>S: wallpaper loaded, then two frames swapped
    Note right of S: journal: "Telling KSplash the desktop is ready: ... after N ms"
    S->>Q: stage "desktop" (once per process)
    Q->>K: last stage reached, splash closes
    Note right of K: journal: "Startup: splash closed over N desktop window(s)"
    K->>K: keep painting the closed splash
    S->>K: next desktop frame
    Note right of K: journal: "Startup: released the closed splash: ... after N ms"
    K->>K: show the desktop
```

## Checking a live login

```bash
journalctl --user -b -o short-precise | grep -E 'plasma-handoff guard|Loading stage|Telling KSplash|Startup: (splash closed|released the closed splash)'
```

Only plasmashell's line is logged by default (`kde.plasmashell` logs at
Info). KWin's `Startup:` lines are `kwin_core` info messages, and that
category defaults to warnings. `Loading stage` lines are ksplashqml debug
messages. To see both for one sign-in, put this in
`~/.config/QtProject/qtlogging.ini`, then remove the file after the check:

```ini
[Rules]
kwin_core.info=true
org.kde.plasma.ksplashqml.debug=true
```

A good sign-in shows, in this order:

1. `Telling KSplash the desktop is ready: desktop painted after N ms`
2. `Startup: splash closed over N desktop window(s)`, with N at least 1
3. `Startup: released the closed splash: desktop presented after N ms`

Signs of trouble: the splash closes **before** plasmashell's line (something
else sent "desktop"), it closes over `0 desktop window(s)`, or either program
reports `timed out`. `Loading stage` lines come from KSplash itself and show
which stages it received.

**Status:** the "once per process" fix (commit `c961249`) was confirmed on the
physical display with build 4bdcfd79 at 21:06 and 21:07 on 2026-11-27 (see
[physical/README.md](physical/README.md)). It has to be running in the
session that logs out, because that session is the one that would send the
stale stage.

## More detail

- [physical/README.md](physical/README.md): tests on this PC, traces, cause and fix
- [vm/README.md](vm/README.md): disposable login test and early measurements
- `physical/`: [startup wallpaper](physical/kwin-6.8.3-on-lock-handoff.patch),
  [splash hold](physical/kwin-6.8.3-splash-hold.patch) and
  [plasmashell](physical/plasma-workspace-6.8.3-ksplash-after-wallpaper.patch) patches
- plasma-handoff-maintenance builds and installs these patches

The sections below are the original project notes.

## Finished experience

After successful sign-in, the login controls disappear and the wallpaper
becomes sharp. The same image stays visible, without a crop or scale jump,
until the desktop appears. No black frame or display blank, no logo or spinner,
and no artificial wait before the desktop accepts input. This is for a fresh
Plasma Wayland login on this PC, not lock or unlock.

A wallpaper-only splash is the first prototype, not the success criterion.
Verify the finished transition on the physical display during a fresh login;
an offscreen preview cannot establish that it is seamless.

## Preview the wallpaper-only splash

The `org.local.wallpaperhandoff` package uses one centered, cropped local
image and no logo, spinner, or animation. The package itself does not delay
KSplash's exit; the [plasmashell patch](physical/plasma-workspace-6.8.3-ksplash-after-wallpaper.patch)
holds back the `desktop` stage until the wallpaper is painted. Fresh sign-ins
on the physical display are verified with this package, the KWin patches and
that plasmashell patch: on 2026-11-27 (build 4bdcfd79) the user reported "all
smooth, no black/dim screens". See [physical/README.md](physical/README.md).

From the project directory, run this in Bash on Wayland. Point `image` at the
sharp desktop wallpaper. Use a JPEG near your display resolution to keep
decoding quick. The sign-in wallpaper can stay partially blurred.

```bash
(
set -eu
image="$HOME/Pictures/desktop-wallpaper.jpg"
test -r "$image"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp -a org.local.wallpaperhandoff "$tmp/"
cp -- "$image" "$tmp/org.local.wallpaperhandoff/contents/splash/wallpaper.jpg"
dbus-run-session -- ksplashqml --test --window --nofork "$tmp/org.local.wallpaperhandoff"
)
```

This opens a preview and does not select a theme or modify the login screen.
The test window closes automatically. Check the image and crop; this preview
cannot measure a black interval during real sign-in. The image is not tracked
in Git.

## What already exists

Plasma 6.8.3 lets you [disable KSplash](https://github.com/KDE/plasma-desktop/blob/v6.8.3/kcms/ksplash/kcm.cpp).
[Older image splashes](https://gist.github.com/hugmanrique/15e477d3c3a22e07f067e44ca76b844c)
are examples, not verified drop-ins. A [KDE discussion](https://discuss.kde.org/t/seamless-visual-log-in-transition-without-vt-blinking/44951)
proposes nearly this exact handoff, but we found no verified implementation
for Plasma Login Manager 6.8.3.

## If the splash is not enough

First distinguish a black frame rendered by the incoming KWin from a display
blank during the virtual-terminal switch. Compare one fresh sign-in with
Splash Screen set to None and one with a matched wallpaper-only splash. If
the black interval precedes the splash, log VT activation and KWin's first
presentation in an isolated test before patching either compositor.

[Plasma Login Manager 6.8.3](https://github.com/KDE/plasma-login-manager/blob/v6.8.3/src/daemon/Display.cpp)
uses separate compositors and VTs. Do not wait for the incoming compositor
to present a physical frame before activating its VT. If the black comes
from KWin, try a wallpaper-backed first frame after normal activation,
using the same on-disk image and crop. Title, animation and unblur can wait.
If the switch itself clears the display, the incoming wallpaper cannot
bridge that interval. KWin already uses
[`drmModeCloseFB`](https://github.com/KDE/kwin/blob/v6.8.3/src/backends/drm/drm_buffer.cpp),
which can preserve the old framebuffer while it is still scanned out;
it does not guarantee scanout across a modeset or link retrain. Do not
change seat ownership or redesign login for a residual hardware blink
without evidence that a small fix can remove it.

Start with the simplest approach that looks smooth on the target machine.
Do not alter the live login configuration during prototyping. This project
does not change the lock or unlock path.

