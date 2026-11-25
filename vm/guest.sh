#!/usr/bin/env bash
set -euo pipefail
[[ $(< /sys/class/dmi/id/product_name) == plasma-login-handoff-test ]]
payload=/opt/probe
theme=org.local.wallpaperhandoff
image=/usr/share/plasma-login-handoff-test/wallpaper.jpg

for pkg in "$payload"/packages/*.pkg.tar.zst; do
    bsdtar -xpf "$pkg" -C / --exclude .PKGINFO --exclude .BUILDINFO --exclude .MTREE --exclude .INSTALL
done
systemd-sysusers plasmalogin.conf
systemd-tmpfiles --create plasmalogin.conf
systemctl daemon-reload
systemctl start systemd-user-sessions.service
depmod -a
modprobe bochs
udevadm settle --timeout=5
[[ $(loginctl show-seat seat0 -p CanGraphical --value) == yes ]]

# The password exists only inside this networkless snapshot.
id probe >/dev/null 2>&1 || useradd -m -s /bin/bash probe
printf '%s\n' 'probe:probe' | chpasswd
install -Dm644 "$payload/$theme/contents/splash/wallpaper.jpg" "$image"
install -d -o probe -g probe /home/probe/.local/share/plasma/look-and-feel
cp -r "$payload/$theme" /home/probe/.local/share/plasma/look-and-feel/
chown -R probe:probe /home/probe/.local
mkdir -p /etc/systemd/user/plasma-ksplash.service.d
printf '%s\n' '[Service]' 'Environment=QT_LOGGING_RULES=org.kde.plasma.ksplashqml.debug=true QT_FORCE_STDERR_LOGGING=1' \
    >/etc/systemd/user/plasma-ksplash.service.d/trace.conf
install -d -o probe -g probe /home/probe/.config
runuser -u probe -- kwriteconfig6 --file ksplashrc --group KSplash --key Theme "$theme"
runuser -u probe -- kwriteconfig6 --file ksplashrc --group KSplash --key Engine KSplashQML
printf '%s\n' '[Greeter]' 'WallpaperPluginId=org.kde.image' '' \
    '[Greeter][Wallpaper][org.kde.image][General]' "Image=file://$image" >/etc/plasmalogin.conf

# Start the standard desktop layout and change only the wallpaper of each desktop.
src=/usr/share/plasma/look-and-feel/org.kde.breeze.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
test -f "$src"
printf '\nfor (const desktop of desktops()) {\n    desktop.wallpaperPlugin = "org.kde.image";\n    desktop.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];\n    desktop.writeConfig("Image", "file://%s");\n}\n' "$image" >>"$src"

if [[ -d $payload/kwin ]]; then
    dropin=/home/probe/.config/systemd/user/plasma-kwin_wayland.service.d
    install -d -o probe -g probe "$dropin"
    printf '%s\n' '[Service]' 'ExecStart=' \
        "ExecStart=$payload/kwin/kwin_wayland_wrapper --xwayland" \
        "Environment=PATH=$payload/kwin:/usr/bin LD_LIBRARY_PATH=$payload/kwin KWIN_LOGIN_VM_MARKER=$(<"$payload/kwin/marker") QT_FORCE_STDERR_LOGGING=1" \
        >"$dropin/marker.conf"
    if [[ -f $payload/kwin/startup-wallpaper ]]; then
        printf 'Environment=KWIN_LOGIN_VM_WALLPAPER=%s\n' "$image" >>"$dropin/marker.conf"
    fi
fi

systemctl start plasmalogin.service
echo LOGIN_VM_GREETER_STARTED
