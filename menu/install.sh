#!/bin/sh
# Copies the menu to ~/.local/share/nier-cosmic/menu and adds "NieR Menu" to the application list. Safe to run again.
set -eu
SRC=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); B="$HOME/.local/share/nier-cosmic"; D="$B/menu"
[ -x "$B/quickshell/bin/quickshell" ] || command -v quickshell >/dev/null || command -v qs >/dev/null || { echo "Quickshell is missing; see the README" >&2; exit 1; }
[ "$SRC" = "$D" ] || { mkdir -p "$D"; cp -r "$SRC/." "$D/"; }
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/nier-menu.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=NieR Menu
Comment=Tabs, menu and search in the style of NieR: Automata
Exec="$D/nier-menu" toggle
Icon=$D/nier-menu.svg
Terminal=false
StartupNotify=false
DESKTOP
echo "installed in $D"
