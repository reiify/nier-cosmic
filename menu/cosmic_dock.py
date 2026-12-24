#!/usr/bin/env python3
"""cosmic_dock.py off|on : take COSMIC's own dock out of the panel list, or put it back if it was there. Its settings stay."""
import json, os, re, sys
f = os.path.expanduser("~/.config/cosmic/com.system76.CosmicPanel/v1/entries")
mark = os.path.expanduser("~/.local/share/nier-cosmic/data/cosmic-dock-was-on")
default = "/usr/share/cosmic/com.system76.CosmicPanel/v1/entries"
read = lambda p: re.findall(r'"([^"]+)"', open(p, encoding="utf-8").read())
now = read(f) if os.path.exists(f) else read(default) if os.path.exists(default) else ["Panel", "Dock"]
if sys.argv[1:] == ["off"]: new = [e for e in now if e != "Dock"]
elif sys.argv[1:] == ["on"]: new = now + ["Dock"] if "Dock" not in now and os.path.exists(mark) else now
else: sys.exit(__doc__)
if new != now:
    os.makedirs(os.path.dirname(mark), exist_ok=True)
    if "Dock" in new: os.remove(mark)
    else: open(mark, "w").close()
    os.makedirs(os.path.dirname(f), exist_ok=True)
    tmp = f + ".nier-tmp"
    open(tmp, "w", encoding="utf-8").write("[\n" + "".join("    %s,\n" % json.dumps(e) for e in new) + "]"); os.replace(tmp, f)
print("COSMIC dock:", "on" if "Dock" in new else "off")
