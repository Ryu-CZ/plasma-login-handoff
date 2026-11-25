"""Log the isolated guest and sample its emulated display around sign-in."""
import json
from pathlib import Path
import re
import socket
import sys
import threading
import time

work, results = map(Path, sys.argv[1:])
start = time.monotonic()


def connect(name):
    client = socket.socket(socket.AF_UNIX)
    for _ in range(100):
        try:
            client.connect(str(work / name))
            client.settimeout(10)
            return client
        except (FileNotFoundError, ConnectionRefusedError):
            time.sleep(.1)
    raise RuntimeError(f"missing {name} socket")


def serial():
    data = b""
    with connect("serial") as client, (results / "serial.log").open("wb") as log:
        client.settimeout(.5)
        client.sendall(b"\necho LOGIN_VM_SERIAL_READY\n")
        deadline = time.monotonic() + 60
        while b"\rLOGIN_VM_SERIAL_READY\r\n" not in data:
            if time.monotonic() > deadline:
                raise RuntimeError("guest console not ready")
            try:
                chunk = client.recv(65536)
            except TimeoutError:
                client.sendall(b"\necho LOGIN_VM_SERIAL_READY\n")
                continue
            if not chunk:
                raise RuntimeError("guest console closed")
            log.write(chunk)
            data = (data + chunk)[-4096:]
        client.sendall(
            b'mkdir -p /opt/probe; mount -o ro /dev/vdb /opt/probe && '
            b'bash /opt/probe/arch-guest-setup.sh; printf "\\nLOGIN_VM_SETUP=%s\\n" "$?"\n'
        )
        while not done.is_set():
            try:
                chunk = client.recv(65536)
            except TimeoutError:
                chunk = b""
            if chunk:
                log.write(chunk)
                log.flush()
                data = (data + chunk)[-4096:]
            match = re.search(rb'\r?\nLOGIN_VM_SETUP=(\d+)\r?\n', data)
            if match and not ready.is_set():
                if match[1] != b"0":
                    raise RuntimeError("guest setup failed")
                ready.set()
            if report.is_set():
                report.clear()
                client.sendall(
                    b'loginctl list-sessions --no-pager; '
                    b's=$(loginctl show-user probe -p Display --value); '
                    b'loginctl show-session "$s" -p Name -p Class -p Type -p Service -p State; '
                    b'journalctl --no-pager -o short-monotonic -u plasmalogin.service; '
                    b'journalctl --no-pager -o short-monotonic --grep="wallpaper|Wallpaper"; '
                    b'journalctl --no-pager -o short-monotonic '
                    b'_SYSTEMD_USER_UNIT=plasma-ksplash.service; '
                    b'journalctl --no-pager -o short-monotonic --grep="LOGIN_VM_FIRST_ATOMIC_COMMIT|LOGIN_VM_LEGACY_MODESET"; '
                    b'grep -F "Image=file:///usr/share/plasma-login-handoff-test/wallpaper.jpg" '
                    b'/home/probe/.config/plasma-org.kde.plasma.desktop-appletsrc; '
                    b'echo LOGIN_VM_REPORT_DONE\n'
                )


ready, done, report = threading.Event(), threading.Event(), threading.Event()
worker = threading.Thread(target=serial, daemon=True)
worker.start()

try:
    with connect("qmp") as client, client.makefile("rwb") as qmp:
        json.loads(qmp.readline())

        def execute(command, **args):
            qmp.write(json.dumps({"execute": command, "arguments": args}).encode() + b"\n")
            qmp.flush()
            while True:
                reply = json.loads(qmp.readline())
                if "error" in reply:
                    raise RuntimeError(reply["error"])
                if "return" in reply:
                    return reply["return"]

        def keys(*names):
            for name in names:
                execute("send-key", keys=[{"type": "qcode", "data": name}], **{"hold-time": 35})
                time.sleep(.06)

        execute("qmp_capabilities")
        if not ready.wait(60):
            raise RuntimeError("guest setup did not finish; see serial.log")
        time.sleep(3)
        execute("screendump", filename=str(results / "greeter.ppm"))
        # The disposable guest selects its only ordinary user, probe.
        keys("p", "r", "o", "b", "e")
        with (results / "frames.tsv").open("w") as log:
            print("enter\t%.6f" % (time.monotonic() - start), file=log)
            keys("ret")
            for index in range(250):
                stamp = time.monotonic() - start
                name = f"frame-{index:03}.png"
                execute("screendump", filename=str(results / name), format="png")
                received = time.monotonic() - start
                print(f"{name}\t{stamp:.6f}\t{received:.6f}", file=log)
                time.sleep(max(0, .04 - (received - stamp)))
        report.set()
        deadline = time.monotonic() + 5
        while b"\nLOGIN_VM_REPORT_DONE\r\n" not in (results / "serial.log").read_bytes():
            if time.monotonic() >= deadline:
                raise RuntimeError("session report did not finish")
            time.sleep(.1)
finally:
    done.set()
    worker.join(timeout=1)
