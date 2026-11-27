#!/usr/bin/env bash
# Development only. This staged and enabled the first physical test on
# 2026-11-25, before plasma-handoff-maintenance took over the live install.
# `enable` needs the old lock-handoff drop-in 90-lock-wallpaper.conf, and
# `rollback` refuses because it would delete the live splash theme.
set -euo pipefail
umask 077

die() { echo "test-session.sh: $*" >&2; exit 1; }

config=${XDG_CONFIG_HOME:-$HOME/.config}
data=${XDG_DATA_HOME:-$HOME/.local/share}
theme=org.local.wallpaperhandoff
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
lock=$HOME/.local/opt/plasma-lock-handoff-6.8.3
prefix=$HOME/.local/opt/plasma-login-handoff-test-6.8.3
unit=$config/systemd/user/plasma-kwin_wayland.service.d
dropin=$unit/95-login-wallpaper-test.conf
theme_dir=$data/plasma/look-and-feel/$theme
splash=$config/ksplashrc

case ${1:-} in
    stage)
        build=${2:?Pass the combined KWin build directory}
        image=${3:?Pass the sharp desktop JPEG}
        test ! -e "$prefix"
        test -r "$image"
        test -x "$build/bin/kwin_wayland"
        test -r "$build/bin/libkwin.so.6"
        test -r "$lock/lib/libKScreenLocker.so.6"
        install -d "$prefix"/{bin,lib}
        install -m755 "$build/bin/"{kwin_wayland,kwin_wayland_wrapper} "$prefix/bin/"
        install -m755 "$build/bin/libkwin.so.6" "$prefix/lib/"
        install -m644 "$image" "$prefix/wallpaper.jpg"
        env LD_LIBRARY_PATH="$prefix/lib:$lock/lib" ldd "$prefix/bin/kwin_wayland" >"$prefix/linkage.txt"
        if grep -F 'not found' "$prefix/linkage.txt"; then exit 1; fi
        grep -F "libkwin.so.6 => $prefix/lib/libkwin.so.6" "$prefix/linkage.txt"
        grep -F "libKScreenLocker.so.6 => $lock/lib/libKScreenLocker.so.6" "$prefix/linkage.txt"
        env LD_LIBRARY_PATH="$prefix/lib:$lock/lib" "$prefix/bin/kwin_wayland" --version
        ;;
    enable)
        test -x "$prefix/bin/kwin_wayland"
        test -r "$prefix/wallpaper.jpg"
        [[ -f $unit/90-lock-wallpaper.conf ]] ||
            die "enable needs $unit/90-lock-wallpaper.conf from the old lock-handoff install; maintenance replaced it. Development only."
        test ! -e "$dropin"
        test ! -e "$theme_dir"
        test ! -e "$prefix/restore"
        mkdir "$prefix/restore"
        if [[ -f $splash ]]; then cp -p "$splash" "$prefix/restore/ksplashrc"; fi
        printf '%s\n' "$splash" "$theme_dir" "$dropin" >"$prefix/restore/paths"
        mkdir -p "${theme_dir%/*}"
        cp -r "$repo/$theme" "$theme_dir"
        install -m644 "$prefix/wallpaper.jpg" "$theme_dir/contents/splash/wallpaper.jpg"
        kwriteconfig6 --file "$splash" --group KSplash --key Theme "$theme"
        kwriteconfig6 --file "$splash" --group KSplash --key Engine KSplashQML
        svcpath=$(systemctl --user show-environment | awk '/^PATH=/{sub(/^PATH=/,"");print}')
        printf '%s\n' '[Service]' 'ExecStart=' \
            "ExecStart=\"$prefix/bin/kwin_wayland_wrapper\" --xwayland" \
            "Environment=\"PATH=$prefix/bin:$lock/bin:${svcpath:-/usr/bin}\" \"LD_LIBRARY_PATH=$prefix/lib:$lock/lib\"" \
            "Environment=\"KWIN_LOGIN_VM_WALLPAPER=$prefix/wallpaper.jpg\"" >"$dropin"
        systemctl --user daemon-reload
        systemctl --user show plasma-kwin_wayland.service -p DropInPaths -p ExecStart
        ;;
    rollback)
        # The theme this would delete is the live splash. To stop using it
        # without deleting anything, select another theme:
        #   kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.kde.breeze.desktop
        # Undo: set the key back to org.local.wallpaperhandoff.
        die "rollback is disabled: it would delete the live splash theme $theme and restore a ksplashrc from 2026-11-19. See physical/README.md, 'Old test scripts'."
        test -f "$prefix/restore/paths"
        mapfile -t paths <"$prefix/restore/paths"
        if [[ -f $prefix/restore/ksplashrc ]]; then
            cp -p "$prefix/restore/ksplashrc" "${paths[0]}"
        else
            rm -f -- "${paths[0]}"
        fi
        rm -f -- "${paths[2]}"
        rm -rf -- "${paths[1]}" "$prefix/restore"
        systemctl --user daemon-reload
        ;;
    *) echo "Usage: bash physical/test-session.sh stage BUILD JPEG | enable | rollback" >&2; exit 2 ;;
esac
