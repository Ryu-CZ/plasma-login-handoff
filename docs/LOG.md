# Log

History, newest first. Current state: [README](../README.md#status).

"The user" saw the screen; "trace" and "journal" are measurements. Physical
tests ran on this PC. Raw traces and VM results are under
`~/.cache/plasma-login-handoff/`.

## 2026-11-27 21:06: send-once fix confirmed (build 4bdcfd79)

Maintenance build 4bdcfd79 has the send-once plasmashell patch (`c961249`) and
the logged splash hold. The user signed in twice and reported "all smooth, no
black/dim screens".

Debug logging for ksplashqml and `kwin_core.info=true` were on, through
`~/.config/QtProject/qtlogging.ini` (removed afterwards).

| Sign-in | KSplash stages | plasmashell | KWin hold |
|---|---|---|---|
| 21:06:36, after more than 60 s at the login screen | initial, kcminit, wm, startPlasma, ksmserver, desktop | "desktop painted after 187 ms" | closed over 1 desktop window, released "desktop presented" after 33 ms |
| 21:07:08, quick re-login | same order, no stale stage | "desktop painted after 173 ms" | released after 41 ms |

- `desktop` was the sixth and last stage both times. KSplash closed only after
  the desktop had painted its wallpaper.
- The quick re-login is the case that failed from 17:02 to 18:39.
- The note from that day says the sign-ins came after a reboot. The last boot
  was at 19:26, before this build was made (20:23). The boot list shows none
  between then and 21:06.
- Commits: `aa80e4c`, `5105a79`.

## 2026-11-27 18:39: still dark, stale `desktop` stage (build d03c8925)

d03c8925 had the paint-watcher plasmashell patch and the logged splash hold.
The 18:39 sign-in was still dark. KSplash exited at 30.948. plasmashell's
delayed `desktop` stage came about 0.7 s later, at 31.652. Another sender had
supplied the sixth stage.

Cause: at logout, plasmashell sent `desktop` with no KSplash running. D-Bus
held the call for the next session
([mechanism](../DESIGN.md#send-desktop-late-and-once)).

| Sign-in | Pending KSplash activation from the previous session | Result |
|---|---|---|
| 12:47 | 12:46:33 | dark frame (user) |
| 13:34 | 13:34:39 | dark ~3 s (trace) |
| 13:35 | none (fresh user manager) | smooth |
| 16:45 | none (fresh user manager) | smooth |
| 17:02 | 17:01:54 | black / dark |
| 17:32 | 17:32:37 | black / dark |
| 17:57 | 17:57:01 | black / dark |
| 18:39 | 18:39:23.555 | black / dark |

- No waiter timed out. The next KSplash consumed each one.
- The VM boots fresh for every login, so it never had a stale call.
- Fix: send `desktop` once per plasmashell process, after the paint watcher
  (`c961249`).

## 2026-11-27 17:57: plasmashell sends `desktop` too early

Traced sign-in on the exact live stack
(`~/.cache/plasma-login-handoff/live-trace-20261127T175818/`):

| Time (s) | Event |
|---|---|
| 12.175 | Startup wallpaper loaded. Modeset fine; frames show the wallpaper |
| 12.766 | KSplash exits: "splash closed, holding it for 0 desktop(s)". No desktop window yet, so the hold had nothing to wait for |
| 12.846–12.894 | plasmashell maps its desktop with four all-black buffers (luma 0/0/0). Output dark (mean 3) |
| 13.333 | Desktop buffer has the wallpaper. Dark for about 0.49 s |

- KSplash exits after six stages. `ShellCorona::checkAllDesktopsUiReady()` sent
  `desktop` once the containment was UI ready: right after `view->show()`,
  before DesktopView had rendered. DesktopView clears to black and the image
  wallpaper loads asynchronously.
- The hold only helps if a desktop window exists when KSplash closes. It
  accepts any buffer, black or not.
- The 18:39 entry shows this sign-in also had a stale `desktop` call pending.
- Fix tried: delay the first `desktop` stage until each wallpaper has loaded,
  then two swapped frames, 5 s limit. Proposed to plasma-lock-handoff, which
  owns the other plasmashell patches.

VM: trace KWin of maintenance build 382521f8, its `share/` QML, normal test
image, load below 4. `desktop` stage relative to the desktop's first wallpaper
buffer:

| plasmashell | Runs | `desktop` stage vs wallpaper frame |
|---|---|---|
| maintenance 382521f8 | 3 | 21, 21, 20 ms **before** |
| plus the patch | 3 | 10, 18, 18 ms **after**; log "desktop painted after 357/432/379 ms" |

- In all six runs the first desktop buffer was black (about 0.8 s). No sampled
  frame was dark because the splash still covered it, as in most physical
  logins.
- The physical failure needs KSplash to finish before the desktop maps or
  paints. The patch was meant to remove that ordering.
- The splash hold got its `Startup:` journal lines. With the plasmashell patch
  it released on the desktop's next commit, 69–245 ms in the VM.
- The logged hold applied to maintenance's KWin sources in place of their
  `kwin-07.patch`. It built: `kwin_wayland` linked, ninja exit 0.
- This did not fix the physical dark frame by itself: see 18:39.
- Commit: `7878695`.

## 2026-11-27 17:32: black frames on maintenance's first build

After maintenance's migration, KWin and plasmashell came from
`~/.local/opt/plasma-handoff/builds/20261127T170749-plasma6.8.3-qt6.12.1-382521f8`.
Its KWin patches 6 and 7 were this repo's startup wallpaper and splash hold at
`a228b8c`. The user saw black frames at the 17:32 sign-in.

- Same as the smooth 16:45 run: startup and splash JPEGs (byte-identical),
  KSplash theme.
- Different: patched plasmashell (maintenance's build instead of the lock
  prefix's), and logout holder v7 for the login screen.
- Since v7 (17:02 and 17:32), the login screen's KWin logged "Atomic commit
  failed: EACCESS" right after the VT switch. At 13:35 and 16:45 it did not.
  Not explained.
- The hold had no logging then, so the journal could not show whether it acted.
- Added `trace-maint.sh` to trace one sign-in on that exact build (`11a8a66`).

## 2026-11-27 17:02–17:05: hold swapped into the live test build

At 17:02, still without the hold, the user saw a black screen at sign-in (not
measured). At 17:05 `hold-swap.sh apply` put the hold build into the live test
prefix from `~/.cache/plasma-login-handoff/hold-stage`, effective at the next
login. Hashes and linkage verified; drop-ins unchanged. Commits: `f3748e9`,
`ee8f962`.

## 2026-11-27 16:45: traced sign-in with the splash hold

- The race happened: KSplash closed at 16:45:18.84 with the desktop buffer
  still black.
- The hold released the splash 22 ms later, when Plasma committed its wallpaper
  frame.
- No sampled frame was dark from KWin's first frame to the desktop with its
  panel. The user reported no black or dimming.
- The trace was then rolled back. Commit: `a228b8c`.

## 2026-11-27 12:47–15:18: dark frame, trace, splash hold

After the 12:47 sign-in the user saw one dark frame. Added an opt-in KWin trace
patch and `trace-session.sh` (build `diag-build`).

VM:

- Plasma's desktop window first mapped with an all-black buffer, under KSplash.
- In 2 of 3 completed logins, KSplash exited before Plasma replaced that
  buffer. One frame (~13 ms) was fully black; the next showed the wallpaper.
- Neither KMS nor the startup wallpaper caused it. The wallpaper is underneath,
  so the opaque desktop window hides it.
- This PC sets `AnimationDurationFactor=0`, so KSplash also disappears in a
  single frame here.

Physical, traced:

| Sign-in | Result |
|---|---|
| 13:34 | Desktop window mapped black before KSplash (~0.25 s dark). KSplash closed at 13:34:57.9 with the desktop buffer still black. Black until Plasma committed the wallpaper at 13:35:00.96: about 3 s, longer than usual because the trace slows painting. The user was not watching |
| 13:35 | Plasma painted before KSplash closed. The user saw a smooth sign-in |

Both did a 0.3 s modeset that switched off eDP-1, which the login screen had
lit. HDMI kept its mode and the trace saw no dark frame from it.

Fix: the [splash hold](../DESIGN.md#splash-hold). 4 of 4 VM logins with it had
no dark frame. Each found the desktop still black when KSplash closed, and
released 0–9 ms later on the wallpaper frame. Commit: `8a55211`.

## 2026-11-25: first physical test

Test build in its own prefix, on top of the lock-handoff build, enabled by one
user-service drop-in (`b02e1fc`).

Staging used `combined-build` and
`~/Pictures/Wallpapers/pexels-raulling-32877800.jpg`. It only copied files, and
checked that KWin loaded the combined library and the existing private screen
locker.

**First sign-in** (`dab30bb`). The user reported "looks smooth" and "wallpaper
also looks continuous". Verified:

- the service ran the test wrapper and its KWin child
- the wallpaper-only KSplash was selected
- both the lock override and the test override were present
- the journal showed the splash service finishing normally
- no Plasma Login Manager (PLM) configuration had been changed for this test

**Login screen set to the sharp desktop JPEG.** The startup frame and KSplash
used byte-identical copies of it. On a fresh login the user confirmed:

- the wallpaper sharpened with no black flash, jump or branding
- the application launcher responded on the first click after the desktop
  appeared
- Meta+L and unlock worked normally

**Split wallpaper (Vandal) restored** in PLM at the user's request (`dcb7adf`).
It was byte-identical to the lock screen's configured image. After another
sign-in the user reported "still looks nice". The KWin wrapper, its child and
the wallpaper-only splash were verified active.

These were visual and functional checks, not frame-by-frame or input-latency
measurements.

## 2026-11-25: startup wallpaper prototype (VM)

KWin paints a centered, cropped-to-fill wallpaper behind startup windows. PLM
and its VT switch unchanged (`80a6361`).

A review (Astra) found no blocker for a reversible startup test. It did find a
bug: the first lock guard kept the image when lock acquisition began. The fix
retires it and repaints fully on `aboutToLock`, or after 10 s (`1f98cee`).

The rebuilt prototype had 0 fully black samples of 250 on a fresh sign-in
(`bootstrap-final-1795613790`). Locking was not tested in that run.

## 2026-11-25: color marker A/B (VM)

Question: is the black gap painted by the incoming KWin? On Astra's advice, only
the incoming compositor's empty background was changed to magenta. Login screen,
VT switch and shell startup unchanged (`b3ea443`, classifier `ea2f016`).

| Run | Transition samples |
|---|---|
| `ab-0-1795613438` (trace only) | 015–020 fully black |
| `ab-1-1795613459` (magenta) | 015–021 magenta at center; no fully black samples |
| `bootstrap-1795613589` (startup wallpaper) | No fully black samples in 250; matching wallpaper before splash and desktop |

Both A/B runs logged a successful incoming atomic KMS ioctl and a real
`plasmalogin` Wayland session. Result: in this VM the sampled black gap is the
incoming KWin painting, not frames missing before KWin took over. A shorter gap
could go unsampled.

## 2026-11-25: baseline, splash only (VM)

Run `run-1795612975`: real PAM login on VT 2. Login screen wallpaper, custom
splash and desktop showed matching test art. No branded splash.

| Frames | Screen |
|---|---|
| 014 | Login controls still visible |
| 015–019 | Completely black (5 samples at ~40 ms intervals) |
| 020 | Wallpaper-only splash |
| by 046 | Desktop panel visible |

Result: **the splash alone leaves a black gap** (`2641b0a`).

## 2026-11-25: plan and wallpaper-only splash

Defined the [finished experience](../DESIGN.md#goal) and built the
`org.local.wallpaperhandoff` splash (`793f472`, `b920179`, `1e823a4`).

The wallpaper-only splash was the first prototype, not the success criterion.
Rules: take the simplest approach that looks smooth on this PC, and leave the
live login configuration alone while prototyping. Title, animation and unblur
could wait.

If the splash was not enough, the plan was:

1. Compare a sign-in with Splash Screen set to None against one with the
   wallpaper-only splash. This separates black painted by the incoming KWin from
   a display blank at the VT switch.
2. If black came before the splash, log VT activation and KWin's first
   presentation in an isolated test. Patch neither compositor before that.
3. If black came from KWin, give it a wallpaper-backed first frame.

Dropped: splash only, because the VM baseline showed black before the splash.

## Superseded

| What | Replaced by | Why |
|---|---|---|
| Splash only | KWin startup wallpaper | Black before the splash (VM baseline) |
| Test prefix with `test-session.sh`, `hold-swap.sh`, `trace-session.sh` and drop-ins 95/96 | plasma-handoff-maintenance builds and guard (2026-11-27) | Tested builds, stock fallback |
| Hold only, plasmashell unchanged | Hold plus delayed, once-only `desktop` stage | KSplash could close before any desktop window existed |
| Delayed `desktop` stage on every screen change | Send once per process | The logout call reached the next session |
