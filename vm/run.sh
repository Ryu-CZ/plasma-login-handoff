#!/usr/bin/env bash
set -euo pipefail
umask 077
cd -- "$(dirname -- "$0")"
base=$(realpath "${1:?Usage: bash vm/run.sh BASE_CACHE NEW_RESULTS_DIR}")
mkdir -- "${2:?Provide a new results directory}"
results=$(realpath "$2")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
theme=org.local.wallpaperhandoff
mkdir -p "$tmp/payload/packages"
cp guest.sh "$tmp/payload/arch-guest-setup.sh"
cp -r "../$theme" "$tmp/payload/"
packages="$base/arch-probe/display-manager"
(cd "$packages"; sha256sum -c <<'SUMS'
f4bb12b64120aef20a0a4b91a80421194156caa283c488cef9449810f4a5d40b  layer-shell-qt-6.8.3-1.1-x86_64_v3.pkg.tar.zst
289f5eb7f398efbe68f709f1e1feb27fe8a56d473614bfc75ce3a7b5d95ca9d6  plasma-login-manager-6.8.3-1-x86_64.pkg.tar.zst
SUMS
)
cp "$packages"/{layer-shell-qt-6.8.3-1.1-x86_64_v3,plasma-login-manager-6.8.3-1-x86_64}.pkg.tar.zst "$tmp/payload/packages/"
# Distinct, nonblack colors expose blanking and make crop differences visible.
magick -size 1280x960 gradient:'#4895d0-#d28b48' -fill '#388b76' \
    -draw 'rectangle 0,0 150,960 rectangle 1130,0 1279,960' \
    "$tmp/payload/$theme/contents/splash/wallpaper.jpg"
if [[ -n ${KWIN_MARKER_BUILD:-} ]]; then
    marker=${KWIN_MARKER:-1}
    [[ $marker == 0 || $marker == 1 ]]
    mkdir "$tmp/payload/kwin"
    printf '%s\n' "$marker" >"$tmp/payload/kwin/marker"
    if [[ ${KWIN_BOOTSTRAP_WALLPAPER:-0} == 1 ]]; then
        touch "$tmp/payload/kwin/startup-wallpaper"
    fi
    cp -L "$KWIN_MARKER_BUILD"/bin/{kwin_wayland,kwin_wayland_wrapper,libkwin.so.6} "$tmp/payload/kwin/"
fi
truncate -s 128M "$tmp/payload.img"
mke2fs -q -F -t ext4 -d "$tmp/payload" "$tmp/payload.img"
qemu="$base/qemu/usr"
env LD_LIBRARY_PATH="$qemu/lib" QEMU_MODULE_DIR="$qemu/lib/qemu" \
    "$qemu/bin/qemu-system-x86_64" -L "$qemu/share/qemu" -accel kvm -machine q35 -cpu host \
    -m 6144 -smp 4 -device VGA -nic none -display none -no-reboot -snapshot \
    -smbios type=1,product=plasma-login-handoff-test \
    -drive "file=$base/arch-system.img,format=raw,if=virtio" \
    -drive "file=$tmp/payload.img,format=raw,if=virtio,readonly=on" \
    -kernel "$base/arch-vmlinuz" \
    -append 'root=/dev/vda rootfstype=ext4 rootwait rw console=ttyS0 systemd.debug_shell=ttyS0 systemd.mask=serial-getty@ttyS0.service systemd.mask=systemd-firstboot.service' \
    -serial "unix:$tmp/serial,server=on,wait=off" -qmp "unix:$tmp/qmp,server=on,wait=off" \
    >"$results/qemu.log" 2>&1 &
vm=$!
trap 'kill "$vm" 2>/dev/null || :; wait "$vm" || :; rm -rf -- "$tmp"' EXIT
python monitor.py "$tmp" "$results"
