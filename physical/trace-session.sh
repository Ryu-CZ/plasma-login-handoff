#!/usr/bin/env bash
# Temporary diagnostic build of the session KWin that logs the sign-in handoff
# ("login-trace:" lines). It lives in its own prefix and is selected by one
# extra drop-in on top of the startup-wallpaper test; rollback removes only that.
set -euo pipefail
umask 077

config=${XDG_CONFIG_HOME:-$HOME/.config}
lock=$HOME/.local/opt/plasma-lock-handoff-6.8.3
test_prefix=$HOME/.local/opt/plasma-login-handoff-test-6.8.3
prefix=$HOME/.local/opt/plasma-login-handoff-trace-6.8.3
unit=$config/systemd/user/plasma-kwin_wayland.service.d
dropin=$unit/96-login-trace.conf

case ${1:-} in
    stage)
        build=${2:?Pass the trace KWin build directory}
        test ! -e "$prefix"
        install -d "$prefix"/{bin,lib}
        install -m755 "$build/bin/"{kwin_wayland,kwin_wayland_wrapper} "$prefix/bin/"
        install -m755 "$build/bin/libkwin.so.6" "$prefix/lib/"
        env LD_LIBRARY_PATH="$prefix/lib:$lock/lib" ldd "$prefix/bin/kwin_wayland" >"$prefix/linkage.txt"
        if grep -F 'not found' "$prefix/linkage.txt"; then exit 1; fi
        grep -F "libkwin.so.6 => $prefix/lib/libkwin.so.6" "$prefix/linkage.txt"
        grep -F "libKScreenLocker.so.6 => $lock/lib/libKScreenLocker.so.6" "$prefix/linkage.txt"
        env LD_LIBRARY_PATH="$prefix/lib:$lock/lib" "$prefix/bin/kwin_wayland" --version
        ;;
    enable)
        test -x "$prefix/bin/kwin_wayland"
        test -f "$unit/95-login-wallpaper-test.conf"
        test ! -e "$dropin"
        svcpath=$(sed -n 's/^Environment="PATH=\([^"]*\)".*/\1/p' "$unit/95-login-wallpaper-test.conf")
        test -n "$svcpath"
        printf '%s\n' '[Service]' 'ExecStart=' \
            "ExecStart=\"$prefix/bin/kwin_wayland_wrapper\" --xwayland" \
            "Environment=\"PATH=${svcpath/#$test_prefix\/bin/$prefix\/bin}\" \"LD_LIBRARY_PATH=$prefix/lib:$lock/lib\"" \
            'Environment=KWIN_LOGIN_TRACE=1' >"$dropin"
        systemctl --user daemon-reload
        systemctl --user show plasma-kwin_wayland.service -p DropInPaths -p ExecStart -p Environment
        ;;
    rollback)
        rm -f -- "$dropin"
        systemctl --user daemon-reload
        systemctl --user show plasma-kwin_wayland.service -p ExecStart
        ;;
    log)
        # The trace of this boot, with the login manager's VT switch for timing.
        journalctl -b -o short-precise --no-pager --grep='login-trace:|Startup: |Telling KSplash|Jumping to VT|Greeter stopping|Message received from greeter: Login|There are no outputs'
        ;;
    *) echo "Usage: bash physical/trace-session.sh stage BUILD | enable | rollback | log" >&2; exit 2 ;;
esac
