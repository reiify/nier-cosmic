#!/usr/bin/env python3
"""What the status line shows: battery, network, volume, and who uses the microphone or a camera.

status.py watch    prints a JSON line at every change, until its input is closed:
                     {"battery": {"level": 64, "plugged": false} or null, "net": "wired", "wifi", "none" or null,
                      "volume": {"level": 40, "muted": false} or null, "mic": ["Firefox"], "camera": ["zoom"]}
status.py users    prints  mic <TAB> name  and  camera <TAB> name

It waits for events and does not ask in circles: nmcli and pactl report changes, the kernel reports the charger and, through
inotify, that a camera is opened. Only the battery level is looked up now and then. What is missing on a system stays null.
"""
import ctypes, glob, json, os, re, selectors, signal, socket, struct, subprocess, sys, time

ENV = dict(os.environ, LC_ALL="C")
libc = ctypes.CDLL(None, use_errno=True)
IN_CLOSE, IN_OPEN, IN_CREATE = 0x18, 0x20, 0x100


def run(*cmd):
    try: return subprocess.run(cmd, env=ENV, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=4).stdout.decode("utf-8", "replace")
    except (OSError, subprocess.TimeoutExpired): return ""
def read(path):
    try: return open(path, encoding="utf-8", errors="replace").read().strip()
    except OSError: return ""


def battery():
    level, plugged = [], False
    for d in glob.glob("/sys/class/power_supply/*"):
        kind = read(d + "/type")
        if kind == "Battery" and read(d + "/scope") != "Device" and read(d + "/capacity").isdigit():       # not that of a mouse
            level.append(int(read(d + "/capacity"))); plugged |= read(d + "/status") in ("Charging", "Full", "Not charging")
        elif kind in ("Mains", "USB") and read(d + "/online") == "1": plugged = True
    return {"level": round(sum(level) / len(level)), "plugged": plugged} if level else None

def net():
    out = run("nmcli", "-t", "-f", "TYPE,STATE", "device")
    up = [l.split(":")[0] for l in out.splitlines() if l.endswith(":connected")]
    return None if not out else "wired" if "ethernet" in up else "wifi" if "wifi" in up else "none"

def volume():
    m = re.search(r"Volume: ([\d.]+)(.*)", run("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"))
    return {"level": round(float(m[1]) * 100), "muted": "MUTED" in m[2]} if m else None

def mic():
    """Programs that record; not those that listen to what the speakers play or only draw a level"""
    try: outs, srcs = (json.loads(run("pactl", "-f", "json", "list", x) or "[]") for x in ("source-outputs", "sources"))
    except ValueError: return []
    monitors = {s.get("index") for s in srcs if s.get("monitor_source") or str(s.get("name", "")).endswith(".monitor")}
    names = set()
    for o in outs:
        p = o.get("properties", {})
        if o.get("corked") or o.get("source") in monitors or p.get("stream.monitor") == "true" or "peak" in str(p.get("media.name", "")).lower(): continue
        names.add(str(p.get("application.name") or p.get("application.process.binary") or p.get("node.name") or "?"))
    return sorted(names)

def camera():
    names = set()
    if not glob.glob("/dev/video*"): return []
    for d in glob.glob("/proc/[0-9]*/fd"):
        try:
            if any(os.readlink(f).startswith("/dev/video") for f in (e.path for e in os.scandir(d))): names.add(read(os.path.dirname(d) + "/comm"))
        except OSError: pass                                  # not ours, or just gone
    return sorted(names - {"wireplumber", ""})                # it only looks what cameras there are

PARTS = {"battery": battery, "net": net, "volume": volume, "mic": mic, "camera": camera}


def watch():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    sel = selectors.DefaultSelector(); sel.register(0, selectors.EVENT_READ, "input")
    state, sent, due, kids, again = {}, None, {k: 0.0 for k in PARTS}, {}, {"nmcli": 0.0, "pactl": 0.0}
    orders = {"nmcli": ["nmcli", "monitor"], "pactl": ["pactl", "subscribe"]}
    def soon(part, delay=.08): due[part] = min(due.get(part, 1e18), time.monotonic() + delay)
    try:                                                      # the kernel's own messages: charger in or out
        k = socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM, 15); k.bind((0, 1)); sel.register(k, selectors.EVENT_READ, "kernel")
    except OSError: pass
    ino = libc.inotify_init1(os.O_CLOEXEC | os.O_NONBLOCK)
    def cameras():
        for v in glob.glob("/dev/video*"): libc.inotify_add_watch(ino, v.encode(), IN_OPEN | IN_CLOSE)
    if ino >= 0: libc.inotify_add_watch(ino, b"/dev", IN_CREATE); cameras(); sel.register(ino, selectors.EVENT_READ, "camera")
    try:
        while True:
            now = time.monotonic()
            for n, at in list(again.items()):                 # started, or started again when the sound server was
                if at > now: continue
                del again[n]
                try: kids[n] = subprocess.Popen(orders[n], env=ENV, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                                preexec_fn=lambda: libc.prctl(1, signal.SIGTERM))
                except OSError: continue                      # not installed
                os.set_blocking(kids[n].stdout.fileno(), False); sel.register(kids[n].stdout, selectors.EVENT_READ, n)
            for part in [p for p, at in due.items() if at <= now]:
                del due[part]; state[part] = PARTS[part]()
            if len(state) == len(PARTS) and state != sent: sent = dict(state); print(json.dumps(state, ensure_ascii=False), flush=True)
            if "battery" not in due: due["battery"] = now + 30
            wait = min(list(due.values()) + list(again.values())) - time.monotonic()
            for key, _ in sel.select(max(0, wait)):
                what = key.data
                if what == "input":
                    if not os.read(0, 4096): return           # the menu is gone
                elif what == "kernel":
                    if b"power_supply" in key.fileobj.recv(65536): soon("battery", .3)
                elif what == "camera":
                    data, p = os.read(ino, 65536), 0
                    while p + 16 <= len(data):
                        _, mask, _, n = struct.unpack_from("iIII", data, p); name = data[p + 16:p + 16 + n]; p += 16 + n
                        if not mask & IN_CREATE: soon("camera", .4)
                        elif name.startswith(b"video"): time.sleep(.3); cameras()
                else:
                    data = key.fileobj.read()
                    if data == b"": sel.unregister(key.fileobj); kids.pop(what).wait(); again[what] = time.monotonic() + 5; continue
                    if what == "nmcli": soon("net", .3)
                    elif data:                                # not "client": our own questions cause those
                        if b"on sink #" in data or b"on server" in data: soon("volume")
                        if b"on source-output" in data: soon("mic", .3)
    finally:
        for c in kids.values(): c.terminate()


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["watch"]: watch()
        elif sys.argv[1:] == ["users"]:
            for part in ("mic", "camera"):
                for name in PARTS[part](): print(part + "\t" + " ".join(name.split()))
        else: raise SystemExit(__doc__)
    except (KeyboardInterrupt, BrokenPipeError): pass
