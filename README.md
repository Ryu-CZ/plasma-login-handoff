# Plasma login wallpaper handoff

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
image and no logo, spinner, or animation. It does not delay the normal KSplash
exit. Plasma 6.8.3 loaded the staged package by ID in an offscreen smoke test;
a fresh sign-in and the physical display transition are not verified yet.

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
