# Patches and tests on this PC

The live session gets its patches from
plasma-handoff-maintenance builds, not from the scripts here. Install, status and
rollback: [README](../README.md#install-and-undo). Test results:
[docs/LOG.md](../docs/LOG.md).

## Patches

| File | Applies to | In maintenance builds |
|---|---|---|
| `kwin-6.8.3-on-lock-handoff.patch` | KWin 6.8.3 with the lock patches: startup wallpaper | Yes |
| `kwin-6.8.3-splash-hold.patch` | On top of the above: splash hold | Yes |
| `plasma-workspace-6.8.3-ksplash-after-wallpaper.patch` | plasma-workspace 6.8.3 with the lock patches: `desktop` stage late and once | Yes |
| `kwin-6.8.3-login-trace.patch` | On top of the splash hold: diagnostic only | No, never |

- Exact patch order and pinned commits: `config/stack.conf` in
  plasma-handoff-maintenance. A new patch commit here reaches a build only after
  that pin moves.
- The startup wallpaper patch is the VM prototype merged with the lock painting
  paths. Do not add `vm/patches/` on top of it.
- The first manual build used KWin 6.8.3 (`3e528155d822`) with the lock
  project's patches, without its guest-trace patch.

## Preview the splash

Opens a test window that closes by itself. It selects no theme and does not touch
the login screen. Run in Bash on Wayland, from the repository root. Set `image`
to the sharp desktop wallpaper, ideally a JPEG near the display resolution to
keep decoding quick.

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

Check the picture and crop. A preview cannot measure black during a real sign-in.
`wallpaper.jpg` is not tracked in Git. The login screen's own wallpaper can stay
partly blurred.

## Trace a sign-in

The trace patch adds `login-trace:` journal lines, only with `KWIN_LOGIN_TRACE=1`
and only for the first 20 s:

- KMS state at takeover, commits, and whether a modeset happened
- startup wallpaper load and retirement
- painted frames: the first 30, then those where the window stack or mean
  brightness changes, and dark ones. Each with brightness at 25 sample points,
  the window stack and each window's own buffer brightness

The trace slows painting, so dark intervals last longer than usual.

`trace-maint.sh` traces KWin on a maintenance build. Its drop-in
`96-login-trace.conf` replaces the guard for KWin only. plasmashell still starts
through the guard and follows `current`. Maintenance's health check skips a KWin
without a matching guard decision.

1. Build KWin from that build's sources
   (`~/.cache/plasma-handoff-maint/runs/<id>/src/kwin`) plus
   `kwin-6.8.3-login-trace.patch`.
2. Run from the repository root:

```bash
bash physical/trace-maint.sh stage TRACE_BUILD_DIR   # copies to ~/.local/opt/plasma-login-handoff-mtrace-6.8.3
bash physical/trace-maint.sh enable      # adds 96-login-trace.conf; only when the user agrees
# log out, sign in, then:
bash physical/trace-maint.sh log         # read only
bash physical/trace-maint.sh rollback    # removes only 96-login-trace.conf
```

On 2026-11-27 the staged trace prefix belongs to build 382521f8, which is no
longer `current`: `enable` refuses, and `stage` refuses while the prefix exists.
Remove that directory before staging again.

Roll back the trace before running maintenance's INSTALL step 3: that step stops
on the extra drop-in.

Broken graphical login: **Ctrl+Alt+F3**, sign in, then

```bash
bash ~/sandbox/pi/plasma-login-handoff/physical/trace-maint.sh rollback
```

## Old test scripts

These predate maintenance. They used the prefixes
`~/.local/opt/plasma-login-handoff-{test,trace}-6.8.3` and drop-ins that
maintenance replaced.

| Script | Did | On this PC on 2026-11-27 |
|---|---|---|
| `test-session.sh stage BUILD JPEG \| enable \| rollback` | Staged the test KWin; added `95-login-wallpaper-test.conf`, installed and selected the splash theme | All three refuse. Development only |
| `hold-swap.sh apply BUILD \| revert` | Swapped the splash-hold build into the test prefix, backup in `pre-hold/` | `apply` refuses (backup exists). `revert` changes only the unused prefix |
| `trace-session.sh stage \| enable \| rollback \| log` | Traced the test KWin with `96-login-trace.conf` | `stage` and `enable` refuse. `log` reads this boot's trace lines |

`test-session.sh rollback` refuses. It would delete the live splash theme
and restore a `ksplashrc` saved on 2026-11-19. `enable` exits with a message:
it needs `90-lock-wallpaper.conf`, which maintenance replaced.

To stop using the splash theme, select another one. Nothing is deleted:

```bash
kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.kde.breeze.desktop
# undo:
kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.local.wallpaperhandoff
```

It takes effect at the next login. System Settings › Splash Screen does the same.

Maintenance's step-3 rollback restores a drop-in that uses the test prefix and
this theme. Ask before removing the prefixes or the theme.
