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
