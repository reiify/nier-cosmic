#!/usr/bin/env python3
"""The programs that sit in the tray, for the menu while COSMIC's panel is away. Needs only Python.

tray.py serve      is the place where programs leave their icon (org.kde.StatusNotifierWatcher), and prints JSON lines:
                     {"items": [{"id": 1, "title": "Steam", "name": "steam", "icon": icon name or file, "status": "Active", "menu": true}]}
                     {"menu": 1, "parent": 0, "entries": [{"id": 5, "label": "Exit", "on": true, "mark": null, "more": false}]}
                     {"done": 1}  it did what it was asked   {"plain": 1}  a click does nothing there, only its menu does
                     {"own": bool, "who": "..."}
                   reads JSON commands: {"do": "activate", "id": 1}   {"do": "menu", "id": 1, "parent": 0}
                                        {"do": "click", "id": 1, "entry": 5}

COSMIC's panel has a service of its own for this, which gives up when the name is taken. So this one has to be gone before the
panel comes back. COSMIC's leaves by itself within two minutes after the panel; until then this one waits in line for the name.
"""
import glob, json, os, re, select, shutil, signal, sys, time
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I leaves this folder out
from bus import BUS, CALL, ERROR, RETURN, SIGNAL, Bus, folder, png

NAME, PATH, ITEM, MENU, PROPS = "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierItem", "com.canonical.dbusmenu", "org.freedesktop.DBus.Properties"
XML = """<node><interface name="org.kde.StatusNotifierWatcher">
<method name="RegisterStatusNotifierItem"><arg type="s" direction="in"/></method><method name="RegisterStatusNotifierHost"><arg type="s" direction="in"/></method>
<property name="RegisteredStatusNotifierItems" type="as" access="read"/><property name="IsStatusNotifierHostRegistered" type="b" access="read"/><property name="ProtocolVersion" type="i" access="read"/>
<signal name="StatusNotifierItemRegistered"><arg type="s"/></signal><signal name="StatusNotifierItemUnregistered"><arg type="s"/></signal><signal name="StatusNotifierHostRegistered"/>
</interface></node>"""
text = lambda v: " ".join(v.split()) if isinstance(v, str) else ""


def pixels(maps):
    """The best of the icons that came as pixels (ARGB) -> PNG: the smallest that is big enough, else the biggest"""
    good = [m for m in maps if isinstance(m, tuple) and len(m) == 3 and 0 < m[0] <= 1024 and 0 < m[1] <= 1024 and len(m[2]) == m[0] * m[1] * 4] if isinstance(maps, list) else []
    if not good: return b""
    w, h, d = min(good, key=lambda m: (m[0] < 32, m[0] if m[0] >= 32 else -m[0]))
    out = bytearray(len(d)); out[0::4], out[1::4], out[2::4], out[3::4] = d[1::4], d[2::4], d[3::4], d[0::4]
    return png((w, h, w * 4, True, 8, 4, bytes(out)))


class Tray:
    def __init__(self):
        self.bus, self.dir = Bus(), folder("tray")
        self.found = {}                    # (folder, icon name) -> file
        self.items, self.count, self.asked, self.sent, self.due = {}, 0, {}, None, 0.0        # id -> item; serial -> what to do with the answer
        if self.bus.call("RequestName", "su", (NAME, 0)) == 2:
            who = self.bus.owner(NAME)[1]; self.tell(own=False, who="COSMIC" if who.startswith("cosmic-applet") else who)
        self.tell(items=[])

    def tell(self, **event): print(json.dumps(event, ensure_ascii=False), flush=True)
    def ask(self, item, path, iface, member, sig="", args=(), then=None):
        """Calls a program without waiting for it: then(values), or then(None) when it refuses"""
        n = self.bus.send(CALL, sig, args, path=path, iface=iface, member=member, to=item["bus"])
        if then: self.asked[n] = (item["id"], then)
    def match(self, item, add):
        for rule in ("type='signal',sender='%s',path='%s',interface='%s'" % (item["bus"], item["path"], ITEM),
                     "type='signal',sender='%s',member='NameOwnerChanged',arg0='%s'" % (BUS, item["bus"])):
            self.bus.call("AddMatch" if add else "RemoveMatch", "s", (rule,))
    def signal(self, member, sig="", *args): self.bus.send(SIGNAL, sig, args, path=PATH, iface=NAME, member=member)

    # ---- coming and going ----
    def register(self, service, sender):
        """Programs say who they are in three ways: a bus name, a path of theirs, or both in one"""
        name, slash, path = service.partition("/")
        name, path = name or sender, "/" + path if slash else "/StatusNotifierItem"
        if not name.startswith(":"): name = self.bus.call("GetNameOwner", "s", (name,))
        if not name or not re.fullmatch(r"[\w:.-]+", name) or not re.fullmatch(r"/[\w/]*", path): return
        if any(i["bus"] == name and i["path"] == path for i in self.items.values()): return
        self.count += 1
        item = self.items[self.count] = {"id": self.count, "bus": name, "path": path, "p": None, "file": "", "n": 0}
        self.match(item, True); self.signal("StatusNotifierItemRegistered", "s", name + path); self.look(item)
    def remove(self, item):
        if self.items.pop(item["id"], None) is None: return
        self.match(item, False); self.drop(item); self.signal("StatusNotifierItemUnregistered", "s", item["bus"] + item["path"]); self.due = time.monotonic()
    def drop(self, item):
        if item["file"]:
            try: os.remove(item["file"])
            except OSError: pass
        item["file"] = ""
    def look(self, item):
        def got(a):
            if a is None or not isinstance(a[0], dict): self.remove(item); return
            item["p"] = a[0]; self.due = self.due or time.monotonic() + .15                    # several often change at once
        self.ask(item, item["path"], PROPS, "GetAll", "s", (ITEM,), got)

    # ---- what the menu sees ----
    def icon(self, item):
        p, urgent = item["p"], item["p"].get("Status") == "NeedsAttention"
        for kind in (("AttentionIcon", "Icon") if urgent else ("Icon",)):
            name, own = p.get(kind + "Name"), p.get("IconThemePath")
            if isinstance(name, str) and name:
                if name.startswith("/"):
                    if os.path.isfile(name): return name
                    name = ""
                elif isinstance(own, str) and own.startswith("/"):                             # it brought its icons along
                    if (own, name) not in self.found:
                        hits = [f for e in ("svg", "png") for f in glob.glob(os.path.join(glob.escape(own), "**", glob.escape(name) + "." + e), recursive=True)]
                        self.found[own, name] = max(hits, key=lambda f: (f.endswith(".svg"), os.path.getsize(f)), default="")
                    if self.found[own, name]: return self.found[own, name]
            data = pixels(p.get(kind + "Pixmap"))
            if data and data != item.get("data"):
                self.drop(item); item["n"] += 1; item["data"] = data
                item["file"] = os.path.join(self.dir, "%d-%d.png" % (item["id"], item["n"]))
                with open(item["file"], "wb") as f: f.write(data)
            if data: return item["file"]
            if isinstance(name, str) and re.fullmatch(r"[\w.+-]+", name): return name
        return ""
    def show(self):
        out = []
        for i in self.items.values():
            p = i["p"]
            if p is None: continue
            tip, ident = p.get("ToolTip"), text(p.get("Id"))
            tip = text(tip[2]) if isinstance(tip, tuple) and len(tip) == 4 else ""
            title = text(p.get("Title"))
            if title in ("", ident):       # "TelegramDesktop", "Claude_status_icon_1"
                own = re.sub(r"_status_icon_\d+$", "", ident)
                title = re.split(r"\s[-–—]\s", tip)[0] if tip and own in ("", "chrome") else re.sub(r"(?<=[a-z])(?=[A-Z])", " ", own) or "?"
            m = p.get("Menu")
            out.append({"id": i["id"], "title": title[:80], "name": ident, "icon": self.icon(i), "status": text(p.get("Status")) or "Active",
                        "menu": isinstance(m, str) and m not in ("", "/", "/NO_DBUSMENU")})
        if out != self.sent: self.sent = out; self.tell(items=out)

    # ---- what the user does ----
    def entries(self, item, parent):
        menu = item["p"].get("Menu")
        def got(a):
            out = []
            try: rows = a[1][2] if a else []
            except (IndexError, TypeError): rows = []
            for r in rows:
                if not (isinstance(r, tuple) and len(r) == 3 and isinstance(r[1], dict)): continue
                q = r[1]
                if q.get("visible") is False or q.get("type") == "separator": continue
                label = re.sub(r"_(.)", r"\1", text(q.get("label")))                          # "_Exit": the letter for the keyboard
                if label: out.append({"id": r[0], "label": label[:120], "on": q.get("enabled") is not False,
                                      "mark": q.get("toggle-state") == 1 if q.get("toggle-type") else None, "more": q.get("children-display") == "submenu"})
            self.tell(menu=item["id"], parent=parent, entries=out)
        # some fill their menu only when they are told that it is about to be shown
        self.ask(item, menu, MENU, "AboutToShow", "i", (parent,), lambda _: self.ask(item, menu, MENU, "GetLayout", "iias", (parent, 1, []), got))
    def command(self, line):
        try: c = json.loads(line); item = self.items.get(c.get("id"))
        except (ValueError, AttributeError): return
        if not item or item["p"] is None: return
        ident, menu = item["id"], isinstance(item["p"].get("Menu"), str)
        if c.get("do") == "activate":
            if item["p"].get("ItemIsMenu") is True and menu: self.tell(plain=ident); return
            self.ask(item, item["path"], ITEM, "Activate", "ii", (0, 0), lambda a: self.tell(**{"plain" if a is None and menu else "done": ident}))
        elif c.get("do") == "menu" and menu: self.entries(item, int(c.get("parent", 0)))
        elif c.get("do") == "click" and menu:
            self.ask(item, item["p"]["Menu"], MENU, "Event", "isvu", (int(c["entry"]), "clicked", ("i", 0), int(time.time()) & 0xffffffff))
            self.tell(done=ident)

    def message(self, m):
        kind, what, a = m["kind"], m.get("member"), m["args"]
        if kind in (RETURN, ERROR):
            ident, then = self.asked.pop(m.get("reply"), (0, None))
            if then and ident in self.items: then(a if kind == RETURN else None)
        elif kind == SIGNAL:
            if what == "NameAcquired" and a == [NAME]: self.tell(own=True, who=""); self.signal("StatusNotifierHostRegistered")
            elif what == "NameLost" and a == [NAME]:
                for i in list(self.items.values()): self.remove(i)
                self.tell(own=False, who=self.bus.owner(NAME)[1])
            elif what == "NameOwnerChanged" and a and a[2] == "":
                for i in [i for i in self.items.values() if i["bus"] == a[0]]: self.remove(i)
            elif m.get("iface") == ITEM:
                for i in self.items.values():
                    if i["bus"] == m.get("sender") and i["path"] == m.get("path"): self.look(i)
        elif kind == CALL:
            values = {"RegisteredStatusNotifierItems": ("as", [i["bus"] + i["path"] for i in self.items.values()]), "IsStatusNotifierHostRegistered": ("b", True), "ProtocolVersion": ("i", 0)}
            out = None
            if what == "RegisterStatusNotifierItem" and m.get("sig") == "s" and a: self.register(a[0], m["sender"]); out = "", ()
            elif what in ("RegisterStatusNotifierHost", "Ping"): out = "", ()
            elif what == "Introspect": out = "s", (XML,)
            elif what == "GetAll": out = "a{sv}", (values,)
            elif what == "Get" and a and len(a) == 2 and a[1] in values: out = "v", (values[a[1]],)
            if m["flags"] & 1: return
            if out: self.bus.send(RETURN, out[0], out[1], reply=m["serial"], to=m["sender"])
            else: self.bus.send(ERROR, "s", ("No such method, or not with these arguments",), error="org.freedesktop.DBus.Error.UnknownMethod", reply=m["serial"], to=m["sender"])

    def run(self):
        pending = b""
        while True:
            while True:
                m = self.bus.next()
                if m is None: break
                self.message(m)
            if self.due and time.monotonic() >= self.due: self.due = 0.0; self.show()
            for f in select.select([self.bus.sock, 0], [], [], max(0, self.due - time.monotonic()) if self.due else None)[0]:
                if f is self.bus.sock: self.bus.fill(); continue
                data = os.read(0, 65536)
                if not data: return                                        # the menu is gone
                *lines, pending = (pending + data).split(b"\n")
                for l in lines: self.command(l)


def main():
    if sys.argv[1:] != ["serve"]: raise SystemExit(__doc__)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    t = Tray()
    try: t.run()
    finally: shutil.rmtree(t.dir, ignore_errors=True)


if __name__ == "__main__":
    try: main()
    except (KeyboardInterrupt, BrokenPipeError): pass
