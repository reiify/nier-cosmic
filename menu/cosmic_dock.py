#!/usr/bin/env python3
"""COSMIC's own dock and top panel: out of its list of panels, and back. Their settings and applets stay.

cosmic_dock.py off|on          the dock; on puts it back only if it was there
cosmic_dock.py panel off|on    the top panel
cosmic_dock.py back            everything that was taken out here
"""
import json, os, re, signal, sys
f = os.path.expanduser("~/.config/cosmic/com.system76.CosmicPanel/v1/entries")
default = "/usr/share/cosmic/com.system76.CosmicPanel/v1/entries"
mark = lambda e: os.path.expanduser("~/.local/share/nier-cosmic/data/cosmic-%s-was-on" % e.lower())
read = lambda p: re.findall(r'"([^"]+)"', open(p, encoding="utf-8").read())
bus = lambda env: (re.search(r"\bDBUS_SESSION_BUS_ADDRESS=[^\0]*?\b(?:path|abstract)=([^,;\0]+)", env) or ["", ""])[1]


def restart_panel():
    """Started with an empty list, cosmic-panel no longer looks at it. End the one of this desktop: cosmic-session starts it again"""
    here = bus("\0".join("%s=%s" % x for x in os.environ.items()))
    for p in filter(str.isdigit, os.listdir("/proc")):
        try:
            if os.path.basename(os.readlink("/proc/%s/exe" % p)).replace(" (deleted)", "") != "cosmic-panel": continue
            if bus(open("/proc/%s/environ" % p, errors="replace").read()) == here: os.kill(int(p), signal.SIGTERM)
        except OSError: pass


now = read(f) if os.path.exists(f) else read(default) if os.path.exists(default) else ["Panel", "Dock"]
a = sys.argv[1:]
if a in (["off"], ["on"]): a = ["dock"] + a
if a == ["back"]: new = [e for e in ("Panel", "Dock") if e not in now and os.path.exists(mark(e))] + now
elif a == ["dock", "on"]: new = now + ["Dock"] if "Dock" not in now and os.path.exists(mark("Dock")) else now
elif a == ["panel", "on"]: new = now if "Panel" in now else ["Panel"] + now
elif a in (["dock", "off"], ["panel", "off"]): new = [e for e in now if e.lower() != a[0]]
else: sys.exit(__doc__)
if new != now:
    os.makedirs(os.path.dirname(mark("Dock")), exist_ok=True)
    for e in ("Panel", "Dock"):
        if e in now and e not in new: open(mark(e), "w").close()
        if e in new and os.path.exists(mark(e)): os.remove(mark(e))
    os.makedirs(os.path.dirname(f), exist_ok=True)
    tmp = f + ".nier-tmp"
    open(tmp, "w", encoding="utf-8").write("[\n" + "".join("    %s,\n" % json.dumps(e) for e in new) + "]"); os.replace(tmp, f)
    if not now: restart_panel()
for e in ("Panel", "Dock"):
    if a[0] in (e.lower(), "back"): print("COSMIC %s:" % e.lower(), "on" if e in new else "off")
