# Disposable login test

Run from the project root:

```bash
mkdir -p ~/.cache/plasma-login-handoff
bash vm/run.sh ~/.cache/plasma-handoff-6.8.3/vm \
    ~/.cache/plasma-login-handoff/run-$(date +%s)
```

This reuses the CachyOS 6.8.3 base disk, kernel, relocated QEMU and
previously signature-checked PLM/layer-shell packages from the lock project's
cache. The runner checks package hashes, boots QEMU with no network and a
snapshot disk, and mounts the payload read-only. No lock patches are loaded.
The guest uses a throwaway account and a generated test image. QMP types
into the real PLM greeter; this is not autologin.

The results directory contains a serial log, greeter screenshot, and sampled
emulated display frames. Check the journal for `Service=plasmalogin`,
`Type=wayland`, and a `Loading QUrl` pointing to the custom splash, not
Breeze. This base image resolved Breeze as a fallback when the package was
staged globally; staging in the guest user's data directory worked.

## First baseline

Run `run-1795612975`: real PAM login on VT 2; PLM wallpaper, custom splash,
and desktop showed matching test artwork. Greeter controls were still visible
in frame 014. Frames 015–019 were completely black (five samples at ~40 ms
intervals), and frame 020 showed the wallpaper-only splash. By frame 046
the desktop panel was visible. No branded splash appeared in this run.

The splash alone is **not seamless**. QMP establishes what the emulated
display showed, not whether the VT transition cleared it or the incoming
compositor submitted black. It also cannot measure a physical display's
signal blanking or rule out flashes between samples.

## Diagnostic A/B

Astra reviewed the 6.8.3 startup and recommended changing only the
incoming compositor's empty background to an obvious color for the first
probe. The greeter compositor, VT switch, and normal shell startup stay
unchanged. The marker is a guest diagnostic, not a login feature.

Apply `patches/kwin-6.8.3-marker.patch` to clean KWin v6.8.3 and build
`kwin_wayland` and `kwin_wayland_wrapper`. Point `KWIN_MARKER_BUILD` at the
build directory and run the command above twice with fresh result directories:
`KWIN_MARKER=0` (trace-only) and `KWIN_MARKER=1` (magenta background).
A black interval replaced by magenta implicates incoming KWin painting.
A remaining black interval cannot be attributed to the VT without more
evidence. The first successful KMS ioctl trace is not a presentation timestamp;
do not directly subtract guest journal timestamps from host screenshot times.

| Run | Transition samples |
| --- | --- |
| `ab-0-1795613438` (trace only) | 015–020 fully black |
| `ab-1-1795613459` (magenta) | 015–021 magenta at center; no fully black samples |
| `bootstrap-1795613589` (startup wallpaper) | No fully black samples in the 250-sample window; matching wallpaper before splash and desktop |

Both A/B runs logged a successful incoming atomic KMS ioctl and a real
`plasmalogin` Wayland session. The color change attributes the sampled
black gap to incoming KWin painting in this VM, not to those frames being
unavailable before KWin took over. A shorter gap could go unsampled.

## Startup wallpaper prototype

Apply `patches/kwin-6.8.3-startup-wallpaper.patch` in addition to the marker
patch, rebuild, and rerun with `KWIN_MARKER=0 KWIN_BOOTSTRAP_WALLPAPER=1`.
The incoming compositor paints a centered aspect crop behind startup
windows. PLM and its VT switch are unchanged. Astra's review found no
blocker for a reversible startup test, but found that the initial lock guard
did not retire the image when lock acquisition began. The prototype now
retires the wallpaper and requests a full repaint on `aboutToLock`, or after
ten seconds if no lock starts. The rebuilt prototype had zero fully black
samples out of 250 on a fresh sign-in (`bootstrap-final-1795613790`).
This run did not actively test locking.

The timeout is a prototype fallback, not a desktop-readiness signal. A
daily-use build should retire on a covering, wallpaper-ready desktop frame
presented on each output. The prototype also fits to the render viewport,
so area screenshots during startup can show a different crop.

Do not install this VM build on the host. The PC already uses a patched
KWin for the separate lock handoff. A reversible physical test must retain
that build's lock changes and use a separate prefix, with a rollback that
restores the existing per-user service override without touching PLM.
Only a fresh physical sign-in can confirm whether this PC's display blanks.
