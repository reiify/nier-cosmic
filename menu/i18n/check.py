#!/usr/bin/env python3
"""check.py         compares every <language>.json here with the texts in the source: missing, unknown, wrong placeholders
check.py --list  prints all texts, grouped by where they appear, as a start for a new language"""
import json, re, sys
from pathlib import Path
here = Path(__file__).resolve().parent; menu = here.parent
src = lambda f: (menu / f).read_text(encoding="utf-8")
Q = r'"((?:[^"\\]|\\.)*)"'
un = lambda s: json.loads('"%s"' % s)

groups = {}
def add(group, items):
    g = groups.setdefault(group, [])
    for s in items:
        if s and re.search(r"[A-Za-z]{2}", s) and not any(s in x for x in groups.values()): g.append(s)

pages, panes, nier, login = src("Pages.qml"), src("Panes.qml"), src("NierMenu.qml"), src("LoginScreen.qml")
add("tabs", [un(x) for x in re.findall(r"label: " + Q, pages)] + ["Windows"])
add("line under a tab's title, capitals", [un(x) for x in re.findall(r"subtitle: " + Q, pages + nier)])
add("second line under a tab's title", [un(x) for x in re.findall(r"purpose: " + Q, pages + nier)])
add("entries of the list on the left, at most about 22 letters", [un(x) for x in re.findall(r"name: " + Q, pages)] + ["Overview"])
add("description of an entry, one line at the bottom, at most about 50 letters", [un(x) for x in re.findall(r"desc: " + Q, pages + nier)])
add("buttons, at most about 40 letters", [un(x) for x in re.findall(r"(?:label: |quiet\(|page\(|hold\(|sure\()" + Q, panes)] + [un(x) for x in re.findall(r"act\(" + Q, nier)] + ["Use the COSMIC Dock", "Use the NieR Dock", "Do Not Disturb", "Show New Ones Again", "Hide the Top Panel", "Show the Top Panel", "Turn Off the History", "Use the COSMIC Lock Screen", "Use the NieR Lock Screen"])
add("placeholder of a text field", [un(x) for x in re.findall(r"placeholder: " + Q, panes)])
code = "".join(f.read_text(encoding="utf-8") for f in sorted(menu.glob("*.qml")))
add("interface", [un(x) for x in re.findall(r"Tr\.t\(" + Q + r"\)", code)] + re.findall(r'\["[^"]*", "([A-Z]+)"\]', nier) + ["WINDOW", "CLOSE", "Menu", "Workspaces"])
add("login and lock screen: their titles, and what the keys at the bottom do", ["Login", "Locked"] + re.findall(r'\["[^"]*", "([A-Z ]+)"\]', login))
add("state of a window", ["active", "minimized", "full screen", "maximized", "other workspace", "open"])

rows = []
for block in re.findall(r"rows: \[(\[.*?\])\]", panes): rows += [un(x) for x in re.findall(Q, block)]
rows += re.findall(r'\["([A-Z][A-Z ]+)", ', nier) + ["NO OPEN WINDOWS", "NO NOTIFICATIONS", "NO BACKGROUND APPS", "NOTHING COPIED YET", "NOT AVAILABLE", "HIDDEN"]
sh = "".join(f.read_text(encoding="utf-8") for f in sorted((menu / "scripts").glob("*.sh")))
for k, v in re.findall(r'\brow "([^"$]+)"(?: "([^"$]*)")?', sh): rows += [k, v]
rows += re.findall(r"printf '([A-Z][A-Z /]+)\\t", sh) + [x.strip() for x in re.findall(r'print "( *[A-Z][A-Z .]+)\\t', sh)]
rows += ["SWAP", "OWN SHORTCUTS", "CPU TEMP", "GPU TEMP", "BROWSER", "TEXT", "IMAGES", "VIDEO", "MUSIC", "TO DO", "DONE", "SPEED", "Games folder"]
skip = {"ENTER", "ESC", "Claude Code", "OS", "CPU", "GPU", "BIOS", "FLATPAK", "SNAP", "UNKNOWN TOPIC", "RESOLV.CONF", "COSMIC", "NieR"}
add("rows of the information panel: name on the left in capitals, value on the right in small letters; both short", [r for r in rows if r not in skip])
add("values that the system's tools print", ["yes", "no", "on", "off", "none", "unknown", "unavailable", "enabled", "disabled", "active", "inactive", "running", "connected",
    "disconnected", "full", "limited", "Playing", "Paused", "Stopped", "CONNECTED", "paired", "REMOVED", "idle", "(enabled)", "(disabled)", "Balanced", "Battery",
    "Performance", "balanced", "power-saver", "performance", "charging", "discharging", "fully-charged", "state", "percentage", "capacity", "time to empty", "time to full",
    "LOCAL TIME", "UNIVERSAL TIME", "RTC TIME", "TIME ZONE", "SYSTEM CLOCK SYNCHRONIZED", "NTP SERVICE", "RTC IN LOCAL TZ", "SYSTEM LOCALE", "X11 LAYOUT", "SERVERS", "DOMAIN", "CURRENT",
    "every entry is shown", "up to date", "COSMIC dock", "NieR dock, on every monitor", "PAPER", "PLATE", "INK", "INK SOFT", "ACCENT", "FONT"])
add("with a number: {} stands for it and must stay; the singular is used with 1", ["{} item", "{} items", "{} window", "{} windows", "{} entry", "{} entries", "{} notification", "{} notifications", "{} package", "{} packages",
    "{} security", "{} app", "{} apps", "{} minute", "{} minutes", "{} hour", "{} hours", "{} day", "{} days", "{} week", "{} weeks", "today {}", "SESSION {}", "{}% (muted)"])
every = [s for g in groups.values() for s in g]

def main():
    if sys.argv[1:] == ["--list"]: print(json.dumps(groups, ensure_ascii=False, indent=1)); return 0
    bad = 0
    for f in sorted(here.glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8")); own = {k for k in d if not k.startswith("@")}
        problems = [("missing", s) for s in every if s not in d] + [("not in the source", s) for s in own - set(every)]
        for k in own & set(every):
            forms = d[k] if isinstance(d[k], list) else [d[k]]
            if isinstance(d[k], list) and (len(forms) != 3 or "{}" not in k): problems.append(("needs three forms and a number", k))
            for v in forms:
                if not isinstance(v, str) or not v.strip(): problems.append(("empty", k))
                elif v.count("{}") != k.count("{}"): problems.append(("placeholder {}", k))
        print("%-8s %d of %d texts%s" % (f.stem, len(own & set(every)), len(every), "" if not problems else ", %d problems" % len(problems)))
        for what, k in problems[:12]: print("   %s: %s" % (what, k))
        bad += len(problems)
    return 1 if bad else 0
sys.exit(main())
