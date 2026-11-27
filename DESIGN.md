# Design

Diagrams and the short version: [README](README.md). History: [docs/LOG.md](docs/LOG.md).

## Goal

For a fresh Plasma Wayland login on this PC:

- After sign-in the login controls disappear and the wallpaper becomes sharp.
- The same picture stays, with no crop or scale jump, until the desktop appears.
- No black frame or display blank. No logo or spinner.
- No artificial wait before the desktop accepts input.

Lock and unlock are out of scope; this project does not change that path.

Only a fresh sign-in on the physical display can accept a change. An offscreen
preview or the VM cannot show what the display does. Check:

1. No black and no loss of signal.
2. No framing jump in the wallpaper, no branding.
3. The desktop accepts input as soon as it appears.
4. After at least 10 s, lock once: the lock wallpaper still works.

To check blur-to-sharp continuity, select the same source picture in the login
screen's settings. With a different picture the test covers black only.

## Decisions

| Decision | Why | Rejected |
|---|---|---|
| KWin draws the wallpaper under all windows from its first frame | The VM showed black painted by the incoming KWin before the splash | Splash theme alone |
| Splash is only the wallpaper, loaded synchronously | No black frame while it loads, nothing branded | A branded or animated splash |
| plasmashell sends `desktop` after the wallpaper is painted, once | KSplash closes on that stage | Sending it when the containment is UI ready (upstream) |
| KWin holds the closed splash until the desktop commits a buffer | Safety net for a desktop that exists but is still black | Relying on the splash's exit timing |
| Leave PLM, seat ownership and VT switching alone | No evidence that a small fix would remove a remaining hardware blink | Redesigning the login handover |

## KWin startup wallpaper

`physical/kwin-6.8.3-on-lock-handoff.patch`

- Enabled by `KWIN_LOGIN_VM_WALLPAPER=<image path>`. The name is left over from
  the VM prototype; the live session uses it.
- Loaded only if the screen is unlocked and the image is at most 4096×4096.
- Centered and cropped to fill the render viewport. Area screenshots during
  startup can show a different crop.
- On this PC the crop matches the desktop's framing: wallpaper and output are
  both 3840×2160.
- Retired with a full repaint after 10 s, or on `aboutToLock`.
- Not painted while the screen is locked.

The 10 s timer is a prototype fallback, not a readiness signal. **Open:** a
daily-use build should retire the image when each output has presented a
covering desktop frame with its wallpaper.

## Splash hold

`physical/kwin-6.8.3-splash-hold.patch`, on top of the startup wallpaper. Active
only if the startup wallpaper loaded.

- When a `ksplashqml` window closes, KWin keeps painting it.
- It waits for every desktop window that exists at that moment.
- It releases the splash for one of these reasons:

| Reason in the journal | Trigger |
|---|---|
| "desktop presented" | The last waited-for window committed a buffer |
| "desktop gone" | The last waited-for window was destroyed |
| "lock" | `aboutToLock` |
| "timed out" | 5 s passed |

- It does not look at the buffer contents.
- With no desktop window at close, it does nothing.

It is needed because plasmashell's desktop window first maps with an all-black
buffer. That opaque window hides the startup wallpaper beneath it.

## Send `desktop` late and once

`physical/plasma-workspace-6.8.3-ksplash-after-wallpaper.patch`

**Late.** Upstream `ShellCorona::checkAllDesktopsUiReady()` sends `desktop` right
after `view->show()`, before DesktopView has rendered. The patch waits, per
DesktopView, for:

1. the wallpaper's `loading == false`
2. `lockWallpaperReady == true`, where the lock patches add that property
3. two swapped frames

After 5 s it sends the stage anyway. With no desktop view it sends at once. It
logs `Telling KSplash the desktop is ready: <reason> after N ms`.

**Once.** plasmashell also calls `checkAllDesktopsUiReady()` when a screen is
removed (`shellcorona.cpp:1350`):

1. At logout the outputs vanish. `all_of` over zero desktop views is true, so
   plasmashell sends `desktop`.
2. No KSplash is running, so D-Bus activates
   `plasma_waitforname org.kde.KSplash`, which queues the call for up to 60 s.
3. If the next sign-in comes within that time, the new ksplashqml receives the
   stale `desktop` as soon as it registers.
4. initial, kcminit, wm, startPlasma, ksmserver and the stale `desktop` make six
   stages. KSplash exits before the new desktop is painted.

The patch sends the stage once per plasmashell process. The fix must run in the
session that **logs out**. So the first valid test is a logout and login from a
session started on the fixed build.

## Limits of the platform

- [Plasma Login Manager 6.8.3](https://github.com/KDE/plasma-login-manager/blob/v6.8.3/src/daemon/Display.cpp)
  uses separate compositors and VTs. Do not wait for the incoming compositor to
  present a physical frame before activating its VT.
- If the VT switch or a modeset itself clears the display, the incoming
  wallpaper cannot cover that interval.
- KWin uses
  [`drmModeCloseFB`](https://github.com/KDE/kwin/blob/v6.8.3/src/backends/drm/drm_buffer.cpp),
  which can keep the old framebuffer on screen while it is still scanned out. It
  does not guarantee scanout across a modeset or link retrain.

## Prior work (checked 2026-11-25)

- Plasma 6.8.3 lets you
  [disable KSplash](https://github.com/KDE/plasma-desktop/blob/v6.8.3/kcms/ksplash/kcm.cpp).
- [KDE discussion](https://discuss.kde.org/t/seamless-visual-log-in-transition-without-vt-blinking/44951):
  proposes nearly this handoff. We found no verified implementation for Plasma
  Login Manager 6.8.3.
- [Older image splashes](https://gist.github.com/hugmanrique/15e477d3c3a22e07f067e44ca76b844c):
  examples, not verified drop-ins.
