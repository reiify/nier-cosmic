#!/usr/bin/env python3
"""The menu's keys among COSMIC's custom shortcuts. Other shortcuts are left as they are.

shortcut.py add|remove     Super+N opens the menu; not when another shortcut has it
shortcut.py clip on|off    Super+V opens the clipboard history; a shortcut that has it is put aside and comes back with off
"""
import os, re, sys
f = os.path.expanduser("~/.config/cosmic/com.system76.CosmicSettings.Shortcuts/v1/custom")
aside = os.path.expanduser("~/.local/share/nier-cosmic/data/super-v-before.ron")
menu = os.path.expanduser("~/.local/share/nier-cosmic/menu/nier-menu")
def entry(key, name, cmd):
    return '''    (
        modifiers: [
            Super,
        ],
        key: "%s",
        description: Some("%s"),
    ): Spawn("%s %s"),
''' % (key, name, menu, cmd)
def other(key):
    """A shortcut with that key as COSMIC writes them: "    (...): Action," """
    return re.search(r'(?m)^    \(\s*modifiers:\s*\[\s*Super,?\s*\],\s*key:\s*"%s",?(?:\s*description:\s*Some\("(?:[^"\\]|\\.)*"\),?)?\s*\):[^\n]*,\n' % key, new)

t = open(f, encoding="utf-8").read() if os.path.exists(f) else "{\n}"
a = sys.argv[1:]
if a in (["add"], ["remove"]): mine, name, on = entry("n", "NieR Menu", "toggle"), "Super+N", a == ["add"]
elif a in (["clip", "on"], ["clip", "off"]): mine, name, on = entry("v", "NieR Clipboard", "clip"), "Super+V", a[1] == "on"
else: sys.exit(__doc__)
key = name[-1].lower()
new = t.replace(mine, "")
if on:
    if not new.startswith("{\n"): sys.exit("unexpected format, nothing changed: " + f)
    had = other(key) if key == "v" else None
    if had:
        os.makedirs(os.path.dirname(aside), exist_ok=True)
        open(aside, "w", encoding="utf-8").write(had[0]); new = new.replace(had[0], "")
        print("put aside until \"clip off\":", (re.search(r'Some\("(.*?)"\)', had[0]) or ["", "another shortcut"])[1])
    if re.search(r'modifiers:\s*\[\s*Super,?\s*\],\s*key:\s*"%s"' % key, new): sys.exit(name + " is already used by another shortcut, nothing changed")
    new = "{\n" + mine + new[2:]
elif key == "v" and os.path.exists(aside):
    if new.startswith("{\n") and not other("v"): new = "{\n" + open(aside, encoding="utf-8").read() + new[2:]
    os.remove(aside)
if new != t:
    os.makedirs(os.path.dirname(f), exist_ok=True)
    tmp = f + ".nier-tmp"; open(tmp, "w", encoding="utf-8").write(new); os.replace(tmp, f)
print(name + ":", "set" if mine in new else "given back" if key == "v" else "not set")
