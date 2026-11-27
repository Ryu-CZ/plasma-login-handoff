# Reversible test on this PC

## Physical result

After enabling the test build and signing out and back in, the user reported
“looks smooth” and “wallpaper also looks continuous.” The active service
was verified to be running both the test wrapper and its KWin child, with
the wallpaper-only KSplash selected. Both the original lock override and
the reversible test override were present. Plasma's journal showed normal
completion of the splash service. No PLM configuration was changed for
this test.

After selecting the sharp desktop JPEG as the greeter's wallpaper source,
the user confirmed all three requested checks on a fresh physical login:
the wallpaper sharpened without a visible black flash, jump, or branding;
the application launcher responded on the first click after the desktop
appeared; and Meta+L and unlock behaved normally. The startup frame and
KSplash use byte-identical copies of the desktop JPEG.

At the user's request, the previous Vandal split wallpaper was then
restored in PLM. Its installed file was verified byte-for-byte against
the image configured for the lock screen. The user signed out and back in
again and reported it “still looks nice.” The combined KWin wrapper and
child and the wallpaper-only splash were verified active afterward.
The test build remains enabled. These are visual and functional checks
on this PC, not frame-by-frame or input-latency measurements.

## Test procedure

This is a native display test of the prototype, not a permanent install.
It leaves the existing lock-handoff prefix and both lock-handoff overrides
in place. Do not restart KWin or log out before the test is ready.

## Build and stage

Start with KWin 6.8.3 (`3e528155d822`), apply the [lock project's managed
patch stack](../../plasma-lock-handoff/DEVELOPMENT.md) without the guest-trace
patch, then apply `kwin-6.8.3-on-lock-handoff.patch`. This is the startup
wallpaper prototype merged with the existing lock painting paths; do not
apply the standalone VM patch or its color marker on top.

Build `kwin_wayland` and `kwin_wayland_wrapper`. From the login project root:

```bash
bash physical/test-session.sh stage ~/.cache/plasma-login-handoff/combined-build \
    "$HOME/Pictures/Wallpapers/pexels-raulling-32877800.jpg"
```

Staging only copies files to `~/.local/opt/plasma-login-handoff-test-6.8.3`.
It checks that KWin loads the combined library but still links to the
existing private screen locker. The image should be the sharp desktop
wallpaper. This PC's current wallpaper and output are both 3840×2160,
so its desktop's fit and the startup image's crop show the same framing.

## Enable, observe and restore

Run `bash physical/test-session.sh enable` only when ready for the test.
It adds one user-service override, installs a user-local KSplash theme
and saves the previous KSplash configuration. It does not change the
PLM greeter. If the greeter has a different picture, this can still test
blackout but cannot verify matching image or blur-to-sharp continuity.
For that acceptance check select the same source image in PLM's settings.

Save your work, then log out and sign in normally. Look for black or loss
of signal, a wallpaper framing jump, any branding, and whether the desktop
accepts input as soon as it appears. After at least ten seconds, lock once
to confirm the separate lock wallpaper still works. Verify the running
compositor in `systemctl --user status plasma-kwin_wayland.service`.

To restore, run `bash physical/test-session.sh rollback` from the project
root, then log out and back in. If graphical login fails, switch to a text
console with **Ctrl+Alt+F3**, sign in, and run:

```bash
bash ~/sandbox/pi/plasma-login-handoff/physical/test-session.sh rollback
```

This removes only the test override and theme and restores the saved
KSplash configuration. Do not remove the original lock-handoff overrides.

## Sign-in dark frame (2026-11-27)

After a sign-in at 12:47 the user saw one dark frame. `kwin-6.8.3-login-trace.patch`
(applied on top of the combined source and `kwin-6.8.3-splash-hold.patch`) adds `login-trace:` journal lines,
active only with `KWIN_LOGIN_TRACE=1` and only for the first 20 seconds.
They cover the KMS state at takeover and whether a modeset happened, the
first commits, the startup wallpaper's load and retirement, and each
painted frame. For each frame it logs brightness at 25 sample points, the
window stack, and the brightness of each window's own buffer.

In the disposable VM, plasmashell's desktop window first maps with an
all-black buffer, under KSplash. In 2 of 3 completed logins, KSplash
exited before Plasma replaced that buffer. One frame (~13 ms) was then
fully black, and the next showed the wallpaper. Neither KMS nor the
startup wallpaper caused it. The wallpaper is underneath, so the opaque
desktop window hides it. This PC sets `AnimationDurationFactor=0`, so
KSplash also disappears in a single frame here.

Two traced physical sign-ins (13:34 and 13:35) confirmed it. At 13:34
Plasma's desktop window mapped black before KSplash (~0.25 s dark).
KSplash then closed at 13:34:57.9, while the desktop buffer was still
black, and the screen stayed black until Plasma committed its wallpaper
at 13:35:00.96. That is about 3 s, longer than usual because the trace
slows painting. The user was not watching that sign-in. At 13:35 Plasma
painted before KSplash closed, and the user saw a smooth sign-in. Both
sign-ins also did a 0.3 s modeset that switched off eDP-1 (the greeter
had lit it). HDMI kept its mode, and the trace saw no dark frame from it.

`kwin-6.8.3-splash-hold.patch` (on top of the combined source) keeps the
closed KSplash window painted until each desktop window present at close
time commits a buffer, a lock starts, or 5 s pass. With it, 4 of 4 VM
logins had no dark frame. Each found the desktop still black when KSplash
closed, and released 0–9 ms later on the wallpaper frame.

A traced physical sign-in with the hold (16:45) hit the race: KSplash
closed at 16:45:18.84 while the desktop buffer was still black. The hold
kept the splash painted and released it 22 ms later, when Plasma
committed its wallpaper frame. No sampled frame was dark from KWin's
first frame to the desktop with its panel, and the user reported no black
or dimming. The trace was then rolled back.

At 17:02, still without the hold, the user saw a black screen at sign-in
(not measured). At 17:05 on 2026-11-27 the hold build was swapped into the
live test prefix with `hold-swap.sh apply` (hashes and linkage verified,
drop-ins unchanged). It takes effect at the next login.

To trace one physical sign-in (on top of the enabled test, which is required):

```bash
bash physical/trace-session.sh stage ~/.cache/plasma-login-handoff/diag-build  # once
bash physical/trace-session.sh enable    # adds 96-login-trace.conf, daemon-reload
# log out, sign in, then:
bash physical/trace-session.sh log
bash physical/trace-session.sh rollback  # removes only 96-login-trace.conf
```

If graphical login fails, use **Ctrl+Alt+F3** and run
`bash ~/sandbox/pi/plasma-login-handoff/physical/trace-session.sh rollback`.

To make the hold the live test build (after the user approves), from the
project root:

```bash
bash physical/hold-swap.sh apply ~/.cache/plasma-login-handoff/hold-stage
```

It backs up the three test-prefix binaries to `pre-hold/`, installs the
hold build and checks linkage. It takes effect at the next login. To undo,
run `bash physical/hold-swap.sh revert`, from a text console
(**Ctrl+Alt+F3**) if needed.

## Dark frames on maintenance's build (17:32)

After maintenance's migration, KWin and plasmashell come from
`~/.local/opt/plasma-handoff/builds/20261127T170749-plasma6.8.3-qt6.12.1-382521f8`
(KWin patches 6 and 7 are this repo's startup-wallpaper and splash-hold
patches at a228b8c). The user saw black frames at the 17:32 sign-in. The
startup and splash JPEGs are byte-identical to the 16:45 run, and the
KSplash theme is unchanged. What differs from 16:45: the patched plasmashell
(maintenance's build instead of the lock prefix's), and logout holder v7 for
the greeter. Since v7 (17:02 and 17:32), the greeter's KWin logs "Atomic
commit failed: EACCESS" right after the VT switch; at 13:35 and 16:45 it did
not. The product hold has no logging, so the journal cannot show whether it
engaged.

`trace-maint.sh` traces one sign-in on that exact build: the same KWin
sources (`~/.cache/plasma-handoff-maint/runs/<id>/src/kwin`) plus
`kwin-6.8.3-login-trace.patch`, run with the build's libraries and ENV. Its
drop-in `96-login-trace.conf` replaces the guard for KWin only. plasmashell
still starts through its guard and follows `current`, and maintenance's
health check skips a KWin without a matching guard decision.

```bash
bash physical/trace-maint.sh stage ~/.cache/plasma-login-handoff/mtrace-build  # done
bash physical/trace-maint.sh enable     # only on the user's word
bash physical/trace-maint.sh log        # after one sign-in
bash physical/trace-maint.sh rollback
```

### Cause (traced live sign-in at 17:57)

The traced sign-in on the exact live stack (log:
`~/.cache/plasma-login-handoff/live-trace-20261127T175818/`) showed this:

- 12.175: startup wallpaper loaded. Modeset fine; frames show the wallpaper.
- 12.766: KSplash exits ("splash closed, holding it for 0 desktop(s)").
  plasmashell has no desktop window yet, so the hold has nothing to wait for.
- 12.846–12.894: plasmashell maps its desktop with four all-black buffers
  (luma 0/0/0). The output is dark (mean 3).
- 13.333: the desktop buffer has the wallpaper. Dark for about 0.49 s.

KSplash exits after six stages; the last is `desktop`, which
`ShellCorona::checkAllDesktopsUiReady()` sends once the containment is UI
ready. That is right after `view->show()`, before the DesktopView has
rendered anything. DesktopView clears to black, and the image wallpaper
loads asynchronously. The KWin hold only helps when a desktop window already
exists when KSplash closes, and it accepts any buffer, black or not.

### Fix: plasmashell sends `desktop` after the wallpaper is on screen

`plasma-workspace-6.8.3-ksplash-after-wallpaper.patch` (on maintenance's
patched plasma-workspace; proposed to plasma-lock-handoff, which owns the
plasmashell patches) delays only the first startup `desktop` stage. It waits
until each DesktopView's wallpaper has `loading == false` and, where it
exists, the lock patches' `lockWallpaperReady == true`, then for two swapped
frames, with a 5 s limit. It logs `Telling KSplash the desktop is ready:
<reason> after N ms`.

VM (trace KWin of maintenance build 382521f8, its share/ QML, normal test
image, load < 4), Plasma's `desktop` stage relative to the desktop's first
wallpaper buffer:

| plasmashell | runs | `desktop` stage vs wallpaper frame |
| --- | --- | --- |
| maintenance 382521f8 | 3 | 21, 21, 20 ms **before** |
| + this patch | 3 | 10, 18, 18 ms **after**; log "desktop painted after 357/432/379 ms" |

In all six runs the desktop's first buffer was black (≈0.8 s in the VM),
and no sampled frame was dark: in the VM the splash still covered it, as in
most physical logins. The physical failure needs KSplash to finish before
the desktop maps or paints; the patch removes that ordering.

`kwin-6.8.3-splash-hold.patch` now also logs `Startup: splash closed over N
desktop window(s)` and `Startup: released the closed splash: <reason> after
N ms` (KWIN_CORE, info). `kwin_core` defaults to warnings, so they appear
only with the logging rule `kwin_core.info=true`. With
the plasmashell patch the hold should release on the desktop's next commit
(69–245 ms in the VM).
The logged hold applies to maintenance's kwin sources in place of their
`kwin-07.patch` and builds (`kwin_wayland` linked, ninja exit 0).

### Still dark at 18:39: a stale `desktop` stage from the previous session

On maintenance build d03c8925 (both patches) the 18:39 sign-in was still
dark. KSplash exited at 30.948, about 0.7 s before plasmashell's (now
delayed) `desktop` stage at 31.652, so some other sender supplied a sixth
stage.

Plasmashell also calls `checkAllDesktopsUiReady()` when a screen is removed
(`shellcorona.cpp:1350`). At logout the outputs vanish, `all_of` over zero
desktop views is true, and it sends `desktop`. No KSplash is running, so
D-Bus activates `plasma_waitforname org.kde.KSplash`, which keeps the call
queued for up to 60 s. If the next sign-in comes within that time, the new
ksplashqml receives the stale `desktop` as soon as it registers: initial,
kcminit, wm, startPlasma, ksmserver and the stale `desktop` make six, and it
exits before the new desktop is painted.

| sign-in | pending KSplash activation from the previous session | result |
| --- | --- | --- |
| 12:47 | 12:46:33 | dark frame (user) |
| 13:34 | 13:34:39 | dark ~3 s (trace) |
| 13:35 | none (fresh user manager) | smooth |
| 16:45 | none (fresh user manager) | smooth |
| 17:02, 17:32, 17:57, 18:39 | 17:01:54, 17:32:37, 17:57:01, 18:39:23.555 | black / dark |

None of those waiters timed out; each was consumed by the next KSplash. The
VM boots fresh for every login, so it never had a stale call.

The patch now sends `desktop` only once per plasmashell process, after
the paint watcher, and never on later screen changes. The session that logs
out must already run it, so the first valid test is a logout/login made
from a session that started on the fixed build.

### Physical result (21:06, build 4bdcfd79)

Maintenance build 4bdcfd79 carries the send-once plasmashell patch
(c961249) and the logged splash hold. After a reboot the user signed in
twice and reported "all smooth, no black/dim screens". ksplashqml debug
logging was on for both sign-ins.

| sign-in | KSplash stages | plasmashell | KWin hold |
| --- | --- | --- | --- |
| 21:06:36, after >60 s at the greeter | initial, kcminit, wm, startPlasma, ksmserver, desktop | "desktop painted after 187 ms" | closed over 1 desktop window, released "desktop presented" after 33 ms |
| 21:07:08, quick re-login | same order, no stale stage | "desktop painted after 173 ms" | released after 41 ms |

`desktop` was the sixth and last stage both times, so KSplash closed only
after Plasma's desktop had painted its wallpaper. The quick re-login is the
case that failed at 17:02–18:39, and it no longer receives a stale stage.
Both sign-ins ran with `kwin_core.info=true` and ksplashqml debug rules in
`~/.config/QtProject/qtlogging.ini`; that file has been removed again. By
default only plasmashell's `Telling KSplash the desktop is ready` line is
logged (`kde.plasmashell` defaults to Info). KWin's `Startup:` hold lines
need `kwin_core.info=true`. A later rebuild could log them with qCWarning
so they show by default.
