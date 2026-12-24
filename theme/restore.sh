#!/usr/bin/env bash
# Puts back the look that apply.sh saved: theme, fonts, panel, dock, terminal, GTK, wallpaper. Nothing else is touched.
set -euo pipefail
B="$(readlink -f "$HOME/.local/share/nier-cosmic/backup-original")"; C="$HOME/.config/cosmic"
[ -d "$B/cosmic" ] || { echo "there is no saved look: $B"; exit 1; }
WALL=$(cat "$B/wallpaper-by" 2>/dev/null || echo fresco)
parts="CosmicTheme.Light CosmicTheme.Light.Builder CosmicTheme.Dark CosmicTheme.Dark.Builder CosmicTk CosmicPanel.Panel CosmicPanel.Dock CosmicTerm CosmicTheme.Mode"
[ "$WALL" = cosmic ] && parts="$parts CosmicBackground CosmicBackground.Light"
[ "$WALL" = cosmic ] && [ -e "$B/dark-saved" ] && parts="$parts CosmicBackground.Dark"
for d in $parts; do
  s="$B/cosmic/com.system76.$d"; t="$C/com.system76.$d"
  [ -d "$s" ] || { rm -rf "$t"; continue; }                                                   # there were no settings: the defaults
  (cd "$s" && find . -type f) | while read -r f; do mkdir -p "$(dirname "$t/$f")"; cmp -s "$s/$f" "$t/$f" || { cp "$s/$f" "$t/$f.nier-tmp"; mv "$t/$f.nier-tmp" "$t/$f"; }; done
  [ ! -d "$t" ] || (cd "$t" && find . -type f) | while read -r f; do [ -e "$s/$f" ] || rm "$t/$f"; done      # keys the theme added
done
rm -rf "$C"/com.system76.CosmicThemeBundle.nier-paper.*                                          # its entry among the themes
[ ! -d "$B/gtk-4.0" ] || cp -a "$B/gtk-4.0/." "$HOME/.config/gtk-4.0/"
[ ! -L "$B/gtk-3.0/gtk.css" ] || ln -sfn "$(readlink "$B/gtk-3.0/gtk.css")" "$HOME/.config/gtk-3.0/gtk.css"
while IFS='=' read -r k v; do gsettings set org.gnome.desktop.interface "$k" "$v"; done < "$B/gsettings.txt"
if [ "$WALL" = fresco ] && [ -f "$B/fresco/config.toml" ]; then
  cp "$B/fresco/config.toml" "$HOME/.config/fresco/config.toml"
  python3 - <<'PY' || true
import os, socket
s = socket.socket(socket.AF_UNIX); s.settimeout(5)
s.connect(os.environ["XDG_RUNTIME_DIR"] + "/fresco/control.sock"); s.sendall(b'{"cmd":"apply"}\n'); s.recv(300)
PY
fi
echo "restored from $B"
