#!/bin/sh
# Removes the menu and the dock: gives COSMIC its dock, top panel, notifications, launcher key and shortcuts back, then deletes the files, the
# application entry and the bundled Quickshell. Does not need the menu to be running or to answer.
# Your tasks, the arranged entries and the kept apps stay in ~/.local/share/nier-cosmic/data. The theme is not touched.
B="$HOME/.local/share/nier-cosmic"; M="$B/menu"; UNIT=nier-menu.service
systemctl --user -q disable --now $UNIT 2>/dev/null
rm -f "$HOME/.config/systemd/user/$UNIT"; systemctl --user daemon-reload 2>/dev/null
[ -f "$B/data/menu.json" ] && sed -i 's/"\(pinned\|dock\|notify\|clip\|side\)":true/"\1":false/g' "$B/data/menu.json"
[ -x "$M/nier-menu" ] && "$M/nier-menu" quit >/dev/null 2>&1
[ -f "$M/scripts/notify.py" ] && python3 -I "$M/scripts/notify.py" restore
[ -f "$M/scripts/lock.py" ] && python3 -I "$M/scripts/lock.py" off
[ -f "$M/cosmic_dock.py" ] && python3 "$M/cosmic_dock.py" back
[ -f "$M/launcher.py" ] && python3 "$M/launcher.py" off
[ -f "$M/shortcut.py" ] && { python3 "$M/shortcut.py" remove; python3 "$M/shortcut.py" clip off; }
rm -f "$HOME/.local/share/applications/nier-menu.desktop"
rm -rf "$M" "$B/quickshell"
