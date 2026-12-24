#!/usr/bin/env python3
"""A history of what was copied, for the menu. Needs only Python.

clipboard.py watch   prints a JSON line at every change, newest first:
                       {"clips": [{"id": 3, "text": "first words", "image": "" or a file, "size": [w, h], "files": 0, "time": "18:40"}]}
                       {"able": false}  the desktop does not let programs see the clipboard
                     and reads commands:  {"do": "pick", "id": 3}  into the clipboard   {"do": "drop", "id": 3}   {"do": "clear"}

Everything stays in memory: text here, pictures in a folder of XDG_RUNTIME_DIR that goes with this program. What a password
manager marks as secret is not taken in. Protocols: ext-data-control-v1, else wlr-data-control-v1, which is the same.
"""
import json, os, re, selectors, shutil, signal, struct, sys, time, urllib.parse
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I leaves this folder out
from bus import folder
from wire import Wire

MANAGERS = ("ext_data_control_manager_v1", "zwlr_data_control_manager_v1")
TEXT = ("text/plain;charset=utf-8", "UTF8_STRING", "text/plain", "STRING", "TEXT")
ALSO = ("text/html", "text/uri-list", "x-special/gnome-copied-files")     # so that copied files and formatted text stay that
SECRET, OURS = "x-kde-passwordManagerHint", "application/x-nier-clip"
MOST, BIG, PATIENCE = 50, 16 << 20, 3.0    # entries; bytes of one; seconds a program has to hand it over


class Clips(Wire):
    KEEP_FDS = True
    def __init__(self):
        super().__init__()
        self.offers, self.current, self.job = {}, 0, None      # offer -> its formats; the one being read
        self.clips, self.count, self.source, self.giving, self.writing = [], 0, 0, {}, {}
        self.sel, self.dir = selectors.DefaultSelector(), folder("clip")
        self.start()
        self.manager = next((self.bound[m] for m in MANAGERS if m in self.bound), 0)
        if self.manager: self.device = self.new("device"); self.send(self.manager, 1, self.device, self.bound["wl_seat"])
    def tell(self, **event): print(json.dumps(event, ensure_ascii=False), flush=True)

    def event(self, obj, kind, op, a):
        if kind == "wl_registry" and op == 0:
            name, iface, ver = a.u(), a.s(), a.u()
            if iface in MANAGERS + ("wl_seat",) and iface not in self.bound: self.bound[iface] = self.new(iface); self.send(obj, 0, name, iface, 1, self.bound[iface])
        elif kind == "device":
            if op == 0: o = a.u(); self.kind[o] = "offer"; self.offers[o] = []
            elif op == 1: self.selected(a.u())
            elif op == 3: self.forget(a.u())                   # what was only marked with the mouse
        elif kind == "offer" and op == 0 and obj in self.offers: self.offers[obj].append(a.s())
        elif kind == "source":
            if op == 0: self.give(a.s(), self.fds.pop(0), obj)
            elif op == 1:                                      # something else was copied
                self.send(obj, 1); self.giving.pop(obj, None)
                if self.source == obj: self.source = 0
    def forget(self, offer):
        if self.offers.pop(offer, None) is not None: self.send(offer, 1); self.kind.pop(offer, None)

    # ---- taking in ----
    def selected(self, offer):
        self.stop()
        if self.current: self.forget(self.current)
        self.current = offer
        kinds = self.offers.get(offer, [])
        if not kinds or SECRET in kinds or OURS in kinds: return
        text = next((t for t in TEXT if t in kinds), None)
        want = [text] + [t for t in ALSO if t in kinds] if text else [t for t in ALSO[1:] + ("image/png",) if t in kinds]
        if want: self.job = {"want": want, "got": {}, "fd": -1, "size": 0}; self.ask()
    def ask(self):
        j = self.job
        if not j["want"]: self.stop(); self.add(j["got"]); return
        j["kind"], j["data"], j["until"] = j["want"].pop(0), [], time.monotonic() + PATIENCE
        r, w = os.pipe(); os.set_blocking(r, False)
        self.send(self.current, 0, j["kind"], fd=w); os.close(w)
        j["fd"] = r; self.sel.register(r, selectors.EVENT_READ, "take")
    def stop(self):
        if self.job and self.job["fd"] >= 0: self.sel.unregister(self.job["fd"]); os.close(self.job["fd"])
        self.job = None
    def take(self):
        j = self.job
        try: data = os.read(j["fd"], 1 << 18)
        except BlockingIOError: return
        j["data"].append(data); j["size"] += len(data)
        if j["size"] > BIG: self.stop(); return
        if data: j["until"] = time.monotonic() + PATIENCE; return
        self.sel.unregister(j["fd"]); os.close(j["fd"]); j["fd"] = -1
        j["got"][j["kind"]] = b"".join(j["data"]); self.ask()

    def add(self, got):
        text = next((got[t] for t in TEXT if t in got), b"").decode("utf-8", "replace")
        image, uris = got.get("image/png", b""), got.get("text/uri-list", b"").decode("utf-8", "replace")
        if not text.strip() and not uris.strip() and not image.startswith(b"\x89PNG\r\n\x1a\n"): return
        same = (text, uris, image)
        old = next((c for c in self.clips if c["same"] == same), None)
        if old: self.clips.remove(old); old["data"] = got; self.clips.insert(0, old)
        else:
            self.count += 1
            c = {"id": self.count, "same": same, "data": got, "file": "", "size": [0, 0]}
            if image and not text.strip() and len(image) > 24:
                c["file"], c["size"] = os.path.join(self.dir, "%d.png" % self.count), list(struct.unpack(">II", image[16:24]))
                with open(c["file"], "wb") as f: f.write(image)
            self.clips.insert(0, c)
        self.clips[0]["time"] = time.strftime("%H:%M")
        # not too many, and not too much altogether
        total = 0
        for i, c in enumerate(list(self.clips)):
            total += sum(map(len, c["data"].values()))
            if i and (i >= MOST or total > 4 * BIG): self.drop(c)
        self.show()
    def drop(self, c):
        self.clips.remove(c)
        if c["file"]:
            try: os.remove(c["file"])
            except OSError: pass
    def show(self):
        out = []
        for c in self.clips:
            text, uris, _ = c["same"]
            files = [os.path.basename(urllib.parse.unquote(u.strip()).rstrip("/")) for u in uris.splitlines() if u.startswith("file:")]
            words = ", ".join(files) if files else " ".join((text or uris)[:2000].split())
            out.append({"id": c["id"], "text": words[:300], "image": c["file"], "size": c["size"], "files": len(files), "time": c["time"]})
        self.tell(clips=out)

    # ---- giving out ----
    def pick(self, c):
        self.source = self.new("source"); self.send(self.manager, 0, self.source)
        data = dict(c["data"]); text = next((data[t] for t in TEXT if t in data), None)
        if text is not None: data.update({t: text for t in TEXT})
        data[OURS] = b"1"
        for t in data: self.send(self.source, 0, t)
        self.giving[self.source] = data
        self.send(self.device, 0, self.source)
        self.clips.remove(c); self.clips.insert(0, c); self.show()
    def give(self, kind, fd, source):
        data = self.giving.get(source, {}).get(kind, b"")
        os.set_blocking(fd, False); self.writing[fd] = data
        self.sel.register(fd, selectors.EVENT_WRITE, "give")
    def write(self, fd):
        try: self.writing[fd] = self.writing[fd][os.write(fd, self.writing[fd][:1 << 16]):]
        except BlockingIOError: return
        except OSError: self.writing[fd] = b""                 # it has lost interest
        if not self.writing[fd]: del self.writing[fd]; self.sel.unregister(fd); os.close(fd)

    def command(self, line):
        try: c = json.loads(line); do = c["do"]
        except (ValueError, KeyError, TypeError): return
        clip = next((x for x in self.clips if x["id"] == c.get("id")), None)
        if do == "clear":
            for x in list(self.clips): self.drop(x)
            self.show()
        elif do == "drop" and clip: self.drop(clip); self.show()
        elif do == "pick" and clip: self.pick(clip)

    def run(self):
        if not self.manager: self.tell(able=False); sys.stdin.read(); return
        self.show()
        self.sel.register(self.sock, selectors.EVENT_READ, "wayland"); self.sel.register(0, selectors.EVENT_READ, "input")
        pending = b""
        while True:
            for key, _ in self.sel.select(max(0, self.job["until"] - time.monotonic()) if self.job else None):
                if key.data == "wayland": self.read()
                elif key.data == "take":
                    if self.job and self.job["fd"] == key.fd: self.take()
                elif key.data == "give":
                    if key.fd in self.writing: self.write(key.fd)
                else:
                    data = os.read(0, 65536)
                    if not data: return                        # the menu is gone
                    *lines, pending = (pending + data).split(b"\n")
                    for l in lines: self.command(l)
            if self.job and time.monotonic() > self.job["until"]: self.stop()


def main():
    if sys.argv[1:] != ["watch"]: raise SystemExit(__doc__)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    c = Clips()
    try: c.run()
    finally: shutil.rmtree(c.dir, ignore_errors=True)


if __name__ == "__main__":
    try: main()
    except (KeyboardInterrupt, BrokenPipeError): pass
