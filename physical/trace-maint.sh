#!/usr/bin/env bash
# Trace one sign-in on maintenance's installed build: the same KWin sources
# plus kwin-6.8.3-login-trace.patch, run with that build's libraries and
# ENV. One extra drop-in replaces the guard for KWin only; plasmashell still
# starts through its guard and follows `current`. Rollback removes the drop-in.
#   stage TRACE_BUILD | enable | rollback | log
set -euo pipefail
umask 077

config=${XDG_CONFIG_HOME:-$HOME/.config}
opt=$HOME/.local/opt/plasma-handoff
prefix=$HOME/.local/opt/plasma-login-handoff-mtrace-6.8.3
unit=$config/systemd/user/plasma-kwin_wayland.service.d
dropin=$unit/96-login-trace.conf

case ${1:-} in
    stage)
        trace=${2:?Pass the trace KWin build directory}
        build=$(readlink -f "$opt/current")
        test ! -e "$prefix"
        install -d "$prefix"/{bin,lib}
        install -m755 "$trace/bin/"{kwin_wayland,kwin_wayland_wrapper} "$prefix/bin/"
        install -m755 "$trace/bin/libkwin.so.6" "$prefix/lib/"
        echo "$build" >"$prefix/BUILD"
        env LD_LIBRARY_PATH="$prefix/lib:$build/lib" ldd "$prefix/bin/kwin_wayland" >"$prefix/linkage.txt"
        if grep -F 'not found' "$prefix/linkage.txt"; then exit 1; fi
        grep -F "libkwin.so.6 => $prefix/lib/libkwin.so.6" "$prefix/linkage.txt"
        grep -F "libKScreenLocker.so.6 => $build/lib/libKScreenLocker.so.6" "$prefix/linkage.txt"
        env LD_LIBRARY_PATH="$prefix/lib:$build/lib" "$prefix/bin/kwin_wayland" --version
        ;;
    enable)
        test -x "$prefix/bin/kwin_wayland"
        build=$(cat "$prefix/BUILD")
        test "$(readlink -f "$opt/current")" = "$build"
        test -f "$unit/90-plasma-handoff.conf"
        test ! -e "$dropin"
        envs=()
        while IFS= read -r line; do
            case $line in '' | '#'*) continue ;; esac
            which=${line%% *}
            [[ $which == kwin || $which == all ]] || continue
            assign=${line#* }
            envs+=("\"${assign//@BUILD@/$build}\"")
        done <"$build/ENV"
        svcpath=$(systemctl --user show-environment | sed -n 's/^PATH=//p')
        printf '%s\n' '# Temporary login trace; remove with physical/trace-maint.sh rollback.' '[Service]' 'ExecStart=' \
            "ExecStart=\"$prefix/bin/kwin_wayland_wrapper\" --xwayland" \
            "Environment=\"PATH=$prefix/bin:$build/bin:${svcpath:-/usr/local/bin:/usr/bin}\" \"LD_LIBRARY_PATH=$prefix/lib:$build/lib\"" \
            "Environment=${envs[*]}" \
            'Environment=KWIN_LOGIN_TRACE=1' >"$dropin"
        systemctl --user daemon-reload
        cat "$dropin"
        ;;
    rollback)
        rm -f -- "$dropin"
        systemctl --user daemon-reload
        systemctl --user show plasma-kwin_wayland.service -p DropInPaths
        ;;
    log)
        journalctl -b -o short-precise --no-pager --grep='login-trace:|Startup: |Telling KSplash|Jumping to VT|Greeter stopping|Message received from greeter: Login|plasma-handoff guard'
        ;;
    *) echo "Usage: bash physical/trace-maint.sh stage TRACE_BUILD | enable | rollback | log" >&2; exit 2 ;;
esac
