# Plasma login wallpaper handoff

A personal Plasma Wayland project: after sign-in, keep the login wallpaper
visible until the desktop appears, without a black flash or a branded loading
screen. Keep this separate from the lock wallpaper handoff.

## First prototype

1. Use the same static image in Plasma Login Manager and the desktop.
2. Check whether a wallpaper-only Plasma splash can replace the loading
   animation on the installed Plasma version.
3. Try it in a disposable Wayland session. Check for a visible black gap,
   a jump in wallpaper crop or scale, and any extra wait before desktop input.

If there is still a gap, distinguish black rendered by the new desktop
compositor from a display blank during the compositor switch before choosing a
fix. Matching wallpaper alone does not guarantee continuous output.

Start with the simplest approach that looks smooth on the target machine.
Do not alter the live login configuration during prototyping. This project
does not change the lock or unlock path.
