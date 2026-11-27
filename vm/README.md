# Disposable login test

Boots a throwaway VM and samples its emulated display around sign-in. It types
the password through QMP into the real Plasma Login Manager (PLM) greeter, with
no autologin.

## Run

From the repository root:

```bash
mkdir -p ~/.cache/plasma-login-handoff
bash vm/run.sh ~/.cache/plasma-handoff-6.8.3/vm \
    ~/.cache/plasma-login-handoff/run-$(date +%s)
bash vm/classify.sh RESULTS_DIR     # black / magenta-center / other, per frame
```

- Reuses the lock project's cache: CachyOS 6.8.3 base disk, kernel, relocated
  QEMU, and the signature-checked PLM and layer-shell packages. The runner
  checks the package hashes.
- QEMU has no network, uses a snapshot disk and mounts the payload read-only.
- Throwaway account, generated test image. No lock patches are loaded.

## Results directory

Serial log, greeter screenshot, 250 frames sampled about every 40 ms, and
`frames.tsv` with host timestamps.

Check in the serial log:

- `Service=plasmalogin` and `Type=wayland`
- a `Loading QUrl` that points to the custom splash, not Breeze. This base image
  fell back to Breeze when the theme was installed globally; the guest user's
  data directory works.

## Patched KWin

| Patch in `patches/` | Effect |
|---|---|
| `kwin-6.8.3-marker.patch` | Logs the first atomic commit or legacy modeset. With `KWIN_MARKER=1`, magenta empty background in the user's compositor |
| `kwin-6.8.3-startup-wallpaper.patch` | On top of the marker patch: the startup wallpaper prototype |

1. Apply to a clean KWin v6.8.3 and build `kwin_wayland` and
   `kwin_wayland_wrapper`.
2. Set `KWIN_MARKER_BUILD` to the build directory and run as above, with a new
   results directory each time:

| Test | Variables |
|---|---|
| Trace only | `KWIN_MARKER=0` |
| Magenta background (default) | `KWIN_MARKER=1` |
| Startup wallpaper | `KWIN_MARKER=0 KWIN_BOOTSTRAP_WALLPAPER=1` |

In an A/B, black replaced by magenta means the incoming KWin painted it. Black
that stays cannot be blamed on the VT switch without more evidence.

The marker is a guest diagnostic, not a login feature. **Do not install this VM
build on the host.** It lacks the lock changes.

## What it cannot show

- Only what the emulated display showed, not whether the VT switch cleared it or
  the compositor submitted black.
- Nothing about a physical display's signal blanking.
- Nothing shorter than the sampling interval.
- Journal times are guest time, frame times are host time. Do not subtract one
  from the other. The first KMS ioctl line is not a presentation time.
- Every run is a fresh boot, so it cannot reproduce state left by a logout.
- `run.sh` cannot set `KWIN_LOGIN_TRACE` or install a patched plasmashell. It
  does not reproduce the 2026-11-27 VM results in the log.

Results: [docs/LOG.md](../docs/LOG.md).
