#!/usr/bin/env python3
"""The desktop's notifications (org.freedesktop.Notifications) for the NieR cards. Needs only Python.

notify.py serve     takes them over from COSMIC and prints one JSON line per event:
                      {"add": {...}} (also a changed one, same id)   {"gone": id}   {"own": bool, "who": "..."}   {"quiet": bool}
                    reads one JSON command per line:
                      {"do": "action", "id": 1, "key": "default"}   {"do": "close", "id": 1, "why": 1 or 2}
                      {"do": "quiet", "on": true}                   {"do": "look"}  (is do-not-disturb on?)
notify.py restore   gives them back to COSMIC

How they change hands: a name on the bus has one owner and COSMIC's service does not let go of it. So this one queues for the
name and ends COSMIC's service. cosmic-session starts that again at once, but it finds the name taken and stays idle. Back it
goes the same way: the name is free, the idle service is ended, the next one takes the name. Other services are left alone.
"""
import html, json, os, re, select, shutil, signal, sys, time, urllib.parse
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I leaves this folder out
from bus import CALL, ERROR, RETURN, SIGNAL, Bus, address, folder, png, program

NAME, PATH = "org.freedesktop.Notifications", "/org/freedesktop/Notifications"
COSMIC = "cosmic-notifications"
QUIET = os.path.expanduser("~/.config/cosmic/com.system76.CosmicNotifications/v1/do_not_disturb")     # shared with COSMIC
KEEP = 100                                 # the oldest ones are dropped after that many
XML = """<!DOCTYPE node PUBLIC "-//freedesktop//DTD D-BUS Object Introspection 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/introspect.dtd">
<node><interface name="org.freedesktop.Notifications">
<method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="CloseNotification"><arg type="u" direction="in"/></method>
<method name="GetCapabilities"><arg type="as" direction="out"/></method>
<method name="GetServerInformation"><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/></method>
<signal name="NotificationClosed"><arg type="u"/><arg type="u"/></signal>
<signal name="ActionInvoked"><arg type="u"/><arg type="s"/></signal>
</interface></node>"""

# ---- what a notification holds ----
TAG = re.compile(r"<(/?)(b|i|u|br|p|a|img|span|div|font)\b[^<>]*>", re.I)


def markup(text):
    """Text with the few tags that notifications may use -> only <b> <i> <u> <br>; everything else is shown as written"""
    text = text[:4000]; out, opened, at = [], [], 0
    plain = lambda t: html.escape(html.unescape(t), quote=False).replace("\n", "<br>")
    for m in TAG.finditer(text):
        out.append(plain(text[at:m.start()])); at = m.end()
        end, tag = m[1], m[2].lower()
        if tag in ("b", "i", "u"):
            if not end: opened.append(tag); out.append("<%s>" % tag)
            while end and tag in opened:
                t = opened.pop(); out.append("</%s>" % t)
                if t == tag: break
        elif tag in ("br", "p") and not end: out.append("<br>")
        elif tag == "img":
            alt = re.search(r"""\balt=(["'])(.*?)\1""", m[0]); out.append(plain(alt[2]) if alt else "")
    out += [plain(text[at:])] + ["</%s>" % t for t in reversed(opened)]
    return re.sub(r"^(\s|<br>)+|(\s|<br>)+$", "", "".join(out))


def picture(ref):
    """An icon name or a local file; nothing that would have to be fetched"""
    if not isinstance(ref, str): return ""
    if ref.startswith("file://"): ref = urllib.parse.unquote(ref[7:])
    if ref.startswith("/"): return ref if os.path.isfile(ref) else ""
    return ref if re.fullmatch(r"[\w.+-]+", ref) else ""


# ---- the service ----
class Service:
    def __init__(self):
        self.bus = Bus()
        # ids go on from the clock: a program may still hold one from before a restart
        self.last, self.count = int(time.time()) % 10 ** 9, 0
        self.live = {}                     # id -> {"resident", "file"}, oldest first
        self.dir = folder("notify")

    def tell(self, **event): print(json.dumps(event, ensure_ascii=False), flush=True)
    def quiet(self):
        try: return open(QUIET).read().strip() == "true"
        except OSError: return False

    def take(self):
        got = self.bus.call("RequestName", "su", (NAME, 4))                # 4: do not queue
        if got in (1, 4): return           # told when the bus confirms it: NameAcquired
        pid, who = self.bus.owner(NAME)
        if who != COSMIC: self.tell(own=False, who=who); return
        if self.bus.call("RequestName", "su", (NAME, 0)) == 2: os.kill(pid, signal.SIGTERM)          # the bus passes the name on

    def signal(self, member, sig, *args): self.bus.send(SIGNAL, sig, args, path=PATH, iface=NAME, member=member)
    def forget(self, i, why):
        n = self.live.pop(i, None)
        if not n: return
        if n["file"]:
            try: os.remove(n["file"])
            except OSError: pass
        self.signal("NotificationClosed", "uu", i, why)

    def notify(self, app, replaces, icon, title, body, actions, hints, timeout):
        i = replaces
        if not i:
            i = self.last + 1
            while i in self.live: i += 1
            self.last = i
        self.count += 1
        file = ""
        content = next((c for c in (png(hints.get(k)) for k in ("image-data", "image_data")) if c), b"")
        image = "" if content else picture(hints.get("image-path")) or picture(hints.get("image_path")) or picture(icon)
        if not content and not image: content = png(hints.get("icon_data"))
        if content:
            image = file = os.path.join(self.dir, "%d-%d.png" % (i, self.count))
            with open(file, "wb") as f: f.write(content)
        old = self.live.pop(i, None)
        if old and old["file"]:
            try: os.remove(old["file"])
            except OSError: pass
        self.live[i] = {"resident": hints.get("resident") is True, "file": file}
        num = lambda k, d: hints[k] if isinstance(hints.get(k), int) else d
        entry = hints.get("desktop-entry")
        self.tell(quiet=self.quiet())
        self.tell(add={"id": i, "app": app.strip(), "entry": entry if isinstance(entry, str) else "",
                       "title": " ".join(title.split())[:300], "body": markup(body), "image": image,
                       "actions": [list(x) for x in zip(actions[::2], actions[1::2])], "urgency": num("urgency", 1), "value": num("value", -1),
                       "transient": bool(hints.get("transient")), "resident": self.live[i]["resident"], "timeout": timeout})
        for o in list(self.live)[:-KEEP]: self.forget(o, 1); self.tell(gone=o)
        return i

    def message(self, m):
        if m["kind"] == SIGNAL:
            if m.get("member") == "NameAcquired" and m["args"] == [NAME]: self.tell(own=True, who="")
            if m.get("member") == "NameLost" and m["args"] == [NAME]: self.tell(own=False, who="")
            return
        if m["kind"] != CALL: return
        what, a = m.get("member"), m["args"]
        try:
            if a is None: raise ValueError
            if what == "Notify" and m.get("sig") == "susssasa{sv}i": out = "u", (self.notify(*a),)
            elif what == "CloseNotification" and m.get("sig") == "u":
                if a[0] in self.live: self.forget(a[0], 3); self.tell(gone=a[0])
                out = "", ()
            elif what == "GetCapabilities": out = "as", (["actions", "body", "body-markup", "icon-static", "persistence"],)
            elif what == "GetServerInformation": out = "ssss", ("nier-cosmic", "nier-cosmic", "1", "1.2")
            elif what == "Introspect": out = "s", (XML,)
            elif what == "Ping": out = "", ()
            elif what == "GetAll": out = "a{sv}", ({},)
            else: raise ValueError
        except ValueError:
            if not m["flags"] & 1: self.bus.send(ERROR, "s", ("No such method, or not with these arguments",), error="org.freedesktop.DBus.Error.UnknownMethod", reply=m["serial"], to=m["sender"])
            return
        if not m["flags"] & 1: self.bus.send(RETURN, out[0], out[1], reply=m["serial"], to=m["sender"])

    def command(self, line):
        try: c = json.loads(line); do = c["do"]
        except (ValueError, KeyError, TypeError): return
        if do == "look": self.tell(quiet=self.quiet())
        elif do == "quiet":
            os.makedirs(os.path.dirname(QUIET), exist_ok=True)
            with open(QUIET + ".nier-tmp", "w") as f: f.write("true" if c.get("on") else "false")
            os.replace(QUIET + ".nier-tmp", QUIET)
            self.tell(quiet=self.quiet())
        elif c.get("id") in self.live:
            if do == "close": self.forget(c["id"], 1 if c.get("why") == 1 else 2)
            elif do == "action":
                self.signal("ActionInvoked", "us", c["id"], str(c.get("key", "default")))
                if not self.live[c["id"]]["resident"]: self.forget(c["id"], 2)

    def run(self):
        self.tell(quiet=self.quiet()); self.take()
        pending = b""
        while True:
            while True:
                m = self.bus.next()
                if m is None: break
                self.message(m)
            for f in select.select([self.bus.sock, 0], [], [])[0]:
                if f is self.bus.sock: self.bus.fill(); continue
                data = os.read(0, 65536)
                if not data: return                                        # the menu is gone
                *lines, pending = (pending + data).split(b"\n")
                for l in lines: self.command(l)


def restore():
    """COSMIC's service of this very bus (there may be others, in a nested desktop) sits idle: end it, the next one takes the name"""
    bus, end = Bus(), time.monotonic() + 3
    while bus.owner(NAME)[0] and time.monotonic() < end:
        if bus.owner(NAME)[1] == COSMIC: break
        time.sleep(.1)                     # ours is just going
    pid, who = bus.owner(NAME)
    if pid: print("notifications:", "COSMIC" if who == COSMIC else who); return
    for p in filter(str.isdigit, os.listdir("/proc")):
        if program(int(p)) != COSMIC: continue
        try: env = dict(x.split("=", 1) for x in open("/proc/%s/environ" % p, errors="replace").read().split("\0") if "=" in x)
        except OSError: continue
        if address(env) == address(): os.kill(int(p), signal.SIGTERM)
    end = time.monotonic() + 8
    while not bus.owner(NAME)[0] and time.monotonic() < end: time.sleep(.2)
    print("notifications:", "COSMIC" if bus.owner(NAME)[1] == COSMIC else "nobody shows them; they come back when you log in again")


def main():
    if sys.argv[1:] == ["restore"]: restore(); return
    if sys.argv[1:] != ["serve"]: raise SystemExit(__doc__)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    s = Service()
    try: s.run()
    finally: shutil.rmtree(s.dir, ignore_errors=True)


if __name__ == "__main__":
    try: main()
    except (KeyboardInterrupt, BrokenPipeError): pass
