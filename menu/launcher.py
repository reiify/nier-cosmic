#!/usr/bin/env python3
"""launcher.py on|off : Super and Super+/ open the NieR menu instead of COSMIC's launcher (which still opens if the menu
cannot start). Only the "Launcher" action is touched; Alt+Tab and the rest stay as they are."""
import os, re, sys
f = os.path.expanduser("~/.config/cosmic/com.system76.CosmicSettings.Shortcuts/v1/system_actions")
line = '    Launcher: "%s toggle || cosmic-launcher",\n' % os.path.expanduser("~/.local/share/nier-cosmic/menu/nier-menu")
t = open(f, encoding="utf-8").read() if os.path.exists(f) else "{\n}"
new = t.replace(line, "")
if sys.argv[1:] == ["on"]:
    if re.search(r"(?m)^\s*Launcher\s*:", new): sys.exit("another launcher is already set in " + f + ", nothing changed")
    if not new.startswith("{\n"): sys.exit("unexpected format, nothing changed: " + f)
    new = "{\n" + line + new[2:]
elif sys.argv[1:] != ["off"]: sys.exit(__doc__)
if new != t:
    os.makedirs(os.path.dirname(f), exist_ok=True)
    tmp = f + ".nier-tmp"; open(tmp, "w", encoding="utf-8").write(new); os.replace(tmp, f)
print("launcher:", "NieR menu" if line in new else "COSMIC")
