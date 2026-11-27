#!/usr/bin/env bash
# Replace the live startup-wallpaper test binaries with the splash-hold build
# (kwin-6.8.3-splash-hold.patch on the combined source), keeping a backup.
# Takes effect at the next login; the running KWin keeps its old files.
set -euo pipefail
umask 077

lock=$HOME/.local/opt/plasma-lock-handoff-6.8.3
prefix=$HOME/.local/opt/plasma-login-handoff-test-6.8.3
backup=$prefix/pre-hold
files=(bin/kwin_wayland bin/kwin_wayland_wrapper lib/libkwin.so.6)

case ${1:-} in
    apply)
        build=${2:?Pass the splash-hold KWin build directory}
        test -d "$prefix/bin"
        test ! -e "$backup"
        for f in "${files[@]}"; do test -r "$build/bin/${f#*/}"; done
        mkdir "$backup" "$backup/bin" "$backup/lib"
        for f in "${files[@]}"; do cp -p "$prefix/$f" "$backup/$f"; done
        # install unlinks the old file, so a running KWin keeps its mapping.
        for f in "${files[@]}"; do install -m755 "$build/bin/${f#*/}" "$prefix/$f"; done
        for f in "${files[@]}"; do cmp "$build/bin/${f#*/}" "$prefix/$f"; done
        env LD_LIBRARY_PATH="$prefix/lib:$lock/lib" ldd "$prefix/bin/kwin_wayland" >"$prefix/linkage.txt"
        if grep -F 'not found' "$prefix/linkage.txt"; then exit 1; fi
        grep -F "libkwin.so.6 => $prefix/lib/libkwin.so.6" "$prefix/linkage.txt"
        grep -F "libKScreenLocker.so.6 => $lock/lib/libKScreenLocker.so.6" "$prefix/linkage.txt"
        echo "Splash-hold build installed; previous files are in $backup"
        ;;
    revert)
        test -d "$backup"
        for f in "${files[@]}"; do install -m755 "$backup/$f" "$prefix/$f"; done
        rm -rf -- "$backup"
        echo "Previous test build restored"
        ;;
    *) echo "Usage: bash physical/hold-swap.sh apply BUILD | revert" >&2; exit 2 ;;
esac
