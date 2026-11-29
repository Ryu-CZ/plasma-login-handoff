# Plasma login wallpaper handoff

> **Moved.** The patches from this repo now live in [plasma-handoff](https://github.com/Ryu-CZ/plasma-handoff), the product repo. This repo keeps the research history and dated results.

Sign in without a black frame, with patches for Plasma 6.8.3 on Wayland. KWin
draws the desktop wallpaper from its first frame. The startup splash shows the
same picture. KWin keeps the closed splash up until the desktop presents a new
frame.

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
- **The splash is only the wallpaper**: no logo, spinner or animation. The theme
  does not delay its own exit.
- **plasmashell says "desktop" late, and once.** It waits for the wallpapers,
  then two swapped frames (5 s limit).
- **The hold is a safety net.** KWin waits for each existing desktop window to
  commit a buffer. A closed window, a lock or 5 s also release it. It ignores
  the buffer's contents. With no desktop window yet, it does nothing.
- KWin accepts images up to 4096×4096. If loading fails, there is no startup
  wallpaper and no splash hold.

**Stale stage, fixed in plasmashell.** At logout plasmashell sent "desktop"
again with no splash running. D-Bus queued the call for up to 60 s. A quick next
sign-in received it and closed its splash too early. The fix must run in the
session that logs out ([details](DESIGN.md#send-desktop-late-and-once)).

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

## Status

As of 2026-11-27. Live build: maintenance 4bdcfd79 (login patches pinned at
`c961249`). Tested on one PC only.

| What | State | Evidence |
|---|---|---|
| Fresh sign-in without black or dim screen | Works | Build 4bdcfd79, 21:06: user report and journal. One sign-in |
| Quick sign-in after logout | Works | Build 4bdcfd79, 21:07: one sign-in, no stale stage |
| Lock and unlock after sign-in | Works | 2026-11-25 test build; recorded for 4bdcfd79 in maintenance's DESIGN.md |
| Wallpaper sharpens from the login screen with no jump or branding | Works | 2026-11-25, by eye, login screen set to the desktop JPEG. The user's split wallpaper was restored afterwards |
| First click on the launcher responds | Works | 2026-11-25, by eye |
| Frame-by-frame check of the display, input latency | Not measured | |
| Lock during the first 10 s | Not tested | |
| Hold released by lock or timeout; plasmashell's 5 s limit | No test recorded | |
| Other PCs and GPUs, other Plasma versions | Not tested | |

## Check a live sign-in

```bash
journalctl --user -b -o short-precise | grep -E 'plasma-handoff guard|Loading stage|Telling KSplash|Startup: (splash closed|released the closed splash)'
```

By default you see the guard's lines and plasmashell's (`kde.plasmashell` logs
at Info). KWin's `Startup:` lines are `kwin_core` info, and that category
defaults to warnings. `Loading stage` lines are ksplashqml debug.

To see those too, add this to `~/.config/QtProject/qtlogging.ini` and sign in.
Create the directory if needed. Remove the added lines after the check.

```ini
[Rules]
kwin_core.info=true
org.kde.plasma.ksplashqml.debug=true
```

A good sign-in has `patched:` guard lines for KWin and plasmashell, then:

1. `Telling KSplash the desktop is ready: desktop painted after N ms`
   (187 and 173 ms at 21:06 and 21:07)
2. `Startup: splash closed over N desktop window(s)`, with N at least 1
3. `Startup: released the closed splash: desktop presented after N ms`
   (33 and 41 ms)

`Loading stage` lines show what KSplash received. At 21:06 and 21:07 the order
was initial, kcminit, wm, startPlasma, ksmserver, desktop.

Signs of trouble:

- The splash closes **before** plasmashell's line: something else sent "desktop".
- It closes over `0 desktop window(s)`.
- Either program reports `timed out`, or plasmashell reports `no desktop`.

## Install and undo

| Part | Installed by | Undo (next login) |
|---|---|---|
| KWin and plasmashell patches | plasma-handoff-maintenance builds; see its `INSTALL.md` | Stock for everything, lock patches included: `mkdir -p ~/.config/plasma-handoff && touch ~/.config/plasma-handoff/disabled`. Remove the file to go back |
| Splash theme `org.local.wallpaperhandoff` | `physical/test-session.sh enable` on 2026-11-25. Maintenance does not install it | Select another theme: `kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.kde.breeze.desktop`. [Details](physical/README.md#old-test-scripts) |

- Broken graphical login: **Ctrl+Alt+F3**, sign in, create the `disabled` file,
  log in again.
- The theme runs in stock `ksplashqml`, so disabling the patches leaves it
  selected.
- `test-session.sh` is development only: `enable` and `rollback` refuse on
  this PC. No script here installs the theme on a fresh setup.

## Known limits

- **The startup picture and the splash picture are fixed copies.** Changing the
  desktop wallpaper does not update them.
- One picture for all monitors, cropped to fill each.
- The startup wallpaper goes after 10 s whether or not the desktop is ready.
- The hold and plasmashell's wait both give up after 5 s. The splash can then
  uncover an unpainted desktop.
- A display blank from the VT switch or a modeset cannot be covered.
- At 13:34 and 13:35 on 2026-11-27, a 0.3 s modeset switched off the laptop
  panel (eDP-1). The login screen had lit it. HDMI kept its mode.
- Area screenshots during startup can show a different crop.
- KWin's `Startup:` lines are hidden by default. A later rebuild could log them
  with `qCWarning`.
- After a Plasma or Qt package update, logins use stock until maintenance has
  rebuilt. Its automatic rebuilds are not enabled (2026-11-27).
- Unexplained: since logout holder v7, the login screen's KWin logged "Atomic
  commit failed: EACCESS" after the VT switch (17:02 and 17:32 on 2026-11-27;
  not at 13:35 or 16:45).
- All physical tests ran with `AnimationDurationFactor=0`.

## More

- [DESIGN.md](DESIGN.md): goal, decisions, how each patch behaves, platform limits
- [physical/README.md](physical/README.md): patches, splash preview, tracing, old scripts
- [vm/README.md](vm/README.md): disposable login test
- [docs/LOG.md](docs/LOG.md): tests, traces, causes, superseded approaches
- Patches: [startup wallpaper](physical/kwin-6.8.3-on-lock-handoff.patch),
  [splash hold](physical/kwin-6.8.3-splash-hold.patch),
  [plasmashell](physical/plasma-workspace-6.8.3-ksplash-after-wallpaper.patch)
