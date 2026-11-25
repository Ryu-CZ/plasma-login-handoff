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
