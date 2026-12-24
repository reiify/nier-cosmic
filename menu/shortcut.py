#!/usr/bin/env python3
"""shortcut.py add|remove : Super+N opens the NieR menu (COSMIC custom shortcuts). Other shortcuts are left as they are."""
import os, re, sys
f = os.path.expanduser("~/.config/cosmic/com.system76.CosmicSettings.Shortcuts/v1/custom")
cmd = os.path.expanduser("~/.local/share/nier-cosmic/menu/nier-menu") + " toggle"
entry = '''    (
        modifiers: [
            Super,
        ],
        key: "n",
        description: Some("NieR Menu"),
    ): Spawn("%s"),
''' % cmd
t = open(f, encoding="utf-8").read() if os.path.exists(f) else "{\n}"
new = t.replace(entry, "")
if sys.argv[1:] == ["add"]:
    if re.search(r'modifiers:\s*\[\s*Super,?\s*\],\s*key:\s*"n"', new): sys.exit("Super+N is already used by another shortcut, nothing changed")
    if not new.startswith("{\n"): sys.exit("unexpected format, nothing changed: " + f)
    new = "{\n" + entry + new[2:]
elif sys.argv[1:] != ["remove"]: sys.exit(__doc__)
if new != t:
    os.makedirs(os.path.dirname(f), exist_ok=True)
    tmp = f + ".nier-tmp"; open(tmp, "w", encoding="utf-8").write(new); os.replace(tmp, f)
print("Super+N:", "set" if entry in new else "not set")
