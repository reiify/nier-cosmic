#!/usr/bin/env python3
"""Open windows of COSMIC: list them and act on them. Speaks the Wayland protocol directly, needs only Python.

windows.py list    prints the windows once
windows.py watch   prints one JSON line at every change and reads commands from stdin, one per line:
                   activate|close|maximize|unmaximize|minimize|unminimize|unfullscreen <id>
                   fullscreen <id> <output>
                   place <id> <output>     bring the window to that monitor and maximize it there
                   layout <number>         switch to that keyboard layout, from 0
                   and {"layout": number} whenever the keyboard layout changes
Protocols: ext-foreign-toplevel-list-v1, cosmic-toplevel-info v3, cosmic-toplevel-management v4, ext-workspace-v1,
cosmic-keyboard-layout v1.
"""
import json, os, selectors, socket, struct, sys, time

STATES = ("maximized", "minimized", "activated", "fullscreen", "sticky")
WANTED = {"wl_seat": 1, "wl_output": 4, "ext_foreign_toplevel_list_v1": 1, "zcosmic_toplevel_info_v1": 3,
          "zcosmic_toplevel_manager_v1": 4, "ext_workspace_manager_v1": 1, "zcosmic_keyboard_layout_manager_v1": 1}


class Args:
    """Reads the arguments of one event."""
    def __init__(self, data): self.d, self.p = data, 0
    def u(self): v = struct.unpack_from("<I", self.d, self.p)[0]; self.p += 4; return v
    def i(self): v = struct.unpack_from("<i", self.d, self.p)[0]; self.p += 4; return v
    def raw(self): n = self.u(); v = self.d[self.p:self.p + n]; self.p += (n + 3) & ~3; return v
    def s(self): return self.raw().rstrip(b"\0").decode("utf-8", "replace")


class Client:
    def __init__(self):
        path = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(path if path.startswith("/") else os.path.join(os.environ["XDG_RUNTIME_DIR"], path))
        self.next_id, self.buf, self.dirty, self.clock = 2, b"", False, 0
        self.kind = {1: "wl_display"}      # object id -> interface
        self.bound = {}                    # interface -> object id (the single ones)
        self.outputs = {}                  # object id -> {"name", "global"}
        self.windows = {}                  # ext handle -> window
        self.by_cosmic = {}                # cosmic handle -> window
        self.groups = {}                   # workspace group -> {"outputs": set, "spaces": set}
        self.spaces = {}                   # workspace -> state bits
        self.synced = set()
        self.keyboard, self.layout = 0, -1   # the object that knows the keyboard layout, and which one it is
        self.registry = self.new("wl_registry"); self.send(1, 1, self.registry)
        self.roundtrip()                   # globals
        for need in ("ext_foreign_toplevel_list_v1", "zcosmic_toplevel_info_v1", "zcosmic_toplevel_manager_v1", "wl_seat"):
            if need not in self.bound: raise SystemExit("this desktop does not offer " + need)
        self.roundtrip(); self.roundtrip()  # windows, then their details

    # ---- wire ----
    def new(self, kind): n = self.next_id; self.next_id += 1; self.kind[n] = kind; return n
    def send(self, obj, op, *args):
        b = b""
        for a in args:
            if isinstance(a, str): e = a.encode() + b"\0"; b += struct.pack("<I", len(e)) + e + b"\0" * (-len(e) % 4)
            else: b += struct.pack("<I", a)
        self.sock.sendall(struct.pack("<II", obj, (len(b) + 8) << 16 | op) + b)
    def roundtrip(self):
        cb = self.new("wl_callback"); self.send(1, 0, cb)
        while cb not in self.synced: self.read()
    def read(self):
        data = self.sock.recv(65536)
        if not data: raise SystemExit("the compositor closed the connection")
        self.buf += data
        while len(self.buf) >= 8:
            obj, x = struct.unpack_from("<II", self.buf); n = x >> 16
            if n < 8: raise SystemExit("broken message")
            if len(self.buf) < n: break
            body, self.buf = self.buf[8:n], self.buf[n:]
            self.event(obj, self.kind.get(obj, ""), x & 0xffff, Args(body))

    # ---- events ----
    def event(self, obj, kind, op, a):
        if kind == "wl_display":
            if op == 0: who, code, msg = a.u(), a.u(), a.s(); raise SystemExit("protocol error %s %d: %s" % (self.kind.get(who), code, msg))
            if op == 1: self.kind.pop(a.u(), None)
        elif kind == "wl_callback": self.synced.add(obj)
        elif kind == "wl_registry":
            name = a.u()
            if op == 0:
                iface, ver = a.s(), a.u()
                if iface in WANTED and (iface == "wl_output" or iface not in self.bound):
                    v = min(ver, WANTED[iface]); o = self.new(iface); self.send(obj, 0, name, iface, v, o)
                    if iface == "wl_output": self.outputs[o] = {"name": "", "global": name}
                    else: self.bound[iface] = o
            else:
                for o in [o for o, d in self.outputs.items() if d["global"] == name]: del self.outputs[o]; self.dirty = True
        elif kind == "wl_seat":
            if op == 0 and a.u() & 2 and not self.keyboard and "zcosmic_keyboard_layout_manager_v1" in self.bound:
                k = self.new("wl_keyboard"); self.send(obj, 1, k)
                self.keyboard = self.new("zcosmic_keyboard_layout_v1"); self.send(self.bound["zcosmic_keyboard_layout_manager_v1"], 0, self.keyboard, k)
        elif kind == "zcosmic_keyboard_layout_v1": self.layout = a.u()
        elif kind == "wl_output":
            if op == 4 and obj in self.outputs: self.outputs[obj]["name"] = a.s(); self.dirty = True
        elif kind == "ext_foreign_toplevel_list_v1":
            if op == 0:
                h = a.u(); self.kind[h] = "ext_foreign_toplevel_handle_v1"
                c = self.new("zcosmic_toplevel_handle_v1"); self.send(self.bound["zcosmic_toplevel_info_v1"], 1, c, h)
                w = {"ext": h, "cosmic": c, "id": "", "title": "", "app": "", "outputs": [], "geo": None, "states": (), "used": 0, "spaces": set()}
                self.windows[h] = self.by_cosmic[c] = w
        elif kind == "ext_foreign_toplevel_handle_v1":
            w = self.windows.get(obj)
            if not w: return
            if op == 0:
                self.send(w["cosmic"], 0); self.send(obj, 0)
                self.windows.pop(obj); self.by_cosmic.pop(w["cosmic"], None); self.kind.pop(obj, None); self.dirty = True
            elif op == 1: self.dirty = True
            elif op == 2: w["title"] = a.s()
            elif op == 3: w["app"] = a.s()
            elif op == 4: w["id"] = a.s()
        elif kind == "zcosmic_toplevel_handle_v1":
            w = self.by_cosmic.get(obj)
            if not w: return
            self.dirty = True
            if op == 4: o = a.u(); w["outputs"] = [x for x in w["outputs"] if x != o] + [o]
            elif op == 5: o = a.u(); w["outputs"] = [x for x in w["outputs"] if x != o]
            elif op == 8:
                raw = a.raw(); st = tuple(STATES[v] for v in struct.unpack("<%dI" % (len(raw) // 4), raw) if v < len(STATES))
                if "activated" in st and "activated" not in w["states"]: self.clock += 1; w["used"] = self.clock
                w["states"] = st
            elif op == 9: o = a.u(); w["geo"] = (o, a.i(), a.i(), a.i(), a.i())
            elif op == 10: w["spaces"].add(a.u())
            elif op == 11: w["spaces"].discard(a.u())
        elif kind == "ext_workspace_manager_v1":
            if op == 0: g = a.u(); self.kind[g] = "ext_workspace_group_handle_v1"; self.groups[g] = {"outputs": set(), "spaces": set()}
            elif op == 1: s = a.u(); self.kind[s] = "ext_workspace_handle_v1"; self.spaces[s] = 0
            elif op == 2: self.dirty = True
        elif kind == "ext_workspace_group_handle_v1":
            g = self.groups.get(obj)
            if not g: return
            if op == 1: g["outputs"].add(a.u())
            elif op == 2: g["outputs"].discard(a.u())
            elif op == 3: g["spaces"].add(a.u())
            elif op == 4: g["spaces"].discard(a.u())
            elif op == 5: self.groups.pop(obj); self.send(obj, 1)
        elif kind == "ext_workspace_handle_v1":
            if op == 3: self.spaces[obj] = a.u()
            elif op == 5:
                self.spaces.pop(obj, None); self.send(obj, 0)
                for g in self.groups.values(): g["spaces"].discard(obj)

    # ---- what the menu sees ----
    def output_name(self, o): return self.outputs.get(o, {}).get("name", "")
    def snapshot(self):
        out = []
        for w in self.windows.values():
            if not w["id"] or not (w["app"] or w["title"]): continue
            o = w["geo"][0] if w["geo"] else (w["outputs"][-1] if w["outputs"] else 0)
            d = {"id": w["id"], "app": w["app"], "title": w["title"], "output": self.output_name(o), "used": w["used"],
                 "geo": list(w["geo"][1:]) if w["geo"] else None,
                 # on the workspace that is showing (or the desktop does not say)
                 "here": not w["spaces"] or any(self.spaces.get(s, 0) & 1 for s in w["spaces"])}
            for s in STATES: d[s] = s in w["states"]
            out.append(d)
        return {"windows": out, "outputs": sorted(o["name"] for o in self.outputs.values() if o["name"])}

    # ---- commands ----
    def find(self, ident): return next((w for w in self.windows.values() if w["id"] == ident), None)
    def command(self, line):
        p = line.split()
        if len(p) == 2 and p[0] == "layout" and p[1].isdigit():
            if self.keyboard: self.send(self.keyboard, 0, int(p[1]))
            return
        w = self.find(p[1]) if len(p) >= 2 else None
        if not w: return
        m, h, seat = self.bound["zcosmic_toplevel_manager_v1"], w["cosmic"], self.bound["wl_seat"]
        simple = {"close": 1, "maximize": 3, "unmaximize": 4, "minimize": 5, "unminimize": 6, "unfullscreen": 8}
        if p[0] in simple: self.send(m, simple[p[0]], h)
        elif p[0] == "activate":
            if "minimized" in w["states"]: self.send(m, 6, h)
            self.send(m, 2, h, seat)
        elif p[0] in ("place", "fullscreen") and len(p) == 3:
            target = next((o for o, d in self.outputs.items() if d["name"] == p[2]), None)
            if target is None: return
            if p[0] == "fullscreen": self.send(m, 7, h, target); return
            if "minimized" in w["states"]: self.send(m, 6, h)
            if "fullscreen" in w["states"]: self.send(m, 8, h)
            now = w["geo"][0] if w["geo"] else (w["outputs"][-1] if w["outputs"] else target)
            space = next((s for g in self.groups.values() if target in g["outputs"] for s in g["spaces"] if self.spaces.get(s, 0) & 1), None)
            if space and (now != target or (w["spaces"] and space not in w["spaces"])):
                if "maximized" in w["states"]: self.send(m, 4, h)
                self.send(m, 13, h, space, target)
            self.send(m, 3, h); self.send(m, 2, h, seat)


def main():
    mode = sys.argv[1] if len(sys.argv) == 2 else ""
    if mode not in ("list", "watch"): raise SystemExit(__doc__)
    c = Client()
    end = time.monotonic() + .6            # states and sizes follow a moment after the windows themselves
    while time.monotonic() < end and any(not w["outputs"] for w in c.windows.values()): time.sleep(.03); c.roundtrip()
    if mode == "list": print(json.dumps(c.snapshot(), ensure_ascii=False, indent=1)); return
    sel = selectors.DefaultSelector(); sel.register(c.sock, selectors.EVENT_READ, "wl"); sel.register(0, selectors.EVENT_READ, "in")
    last, sent, pending, layout = None, 0.0, b"", -1
    c.dirty = True
    while True:
        if c.layout != layout: layout = c.layout; print(json.dumps({"layout": layout}), flush=True)
        if c.dirty and time.monotonic() - sent >= .06:                 # at most ~16 lines a second while a window is dragged
            c.dirty = False; sent = time.monotonic(); text = json.dumps(c.snapshot(), ensure_ascii=False)
            if text != last: last = text; print(text, flush=True)
        for key, _ in sel.select(.06 if c.dirty else None):
            if key.data == "wl": c.read()
            else:
                data = os.read(0, 4096)
                if not data: return                                   # the menu is gone
                pending += data
                *lines, pending = pending.split(b"\n")
                for l in lines: c.command(l.decode("utf-8", "replace"))


if __name__ == "__main__":
    try: main()
    except (KeyboardInterrupt, BrokenPipeError): pass
