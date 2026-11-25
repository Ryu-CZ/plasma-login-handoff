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
