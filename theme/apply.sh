#!/usr/bin/env bash
# Gives COSMIC the NieR look: colours, fonts, square flat panel and dock, terminal colours, wallpaper.
# The first run saves the current look; restore.sh puts it back.
set -euo pipefail
SRC="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"; BASE="$HOME/.local/share/nier-cosmic"; C="$HOME/.config/cosmic"; B="$BASE/backup-original"
FRESCO="$HOME/.config/fresco/config.toml"            # Fresco, a live wallpaper app, owns the wallpaper when it runs
if pgrep -x frescod >/dev/null && [ -f "$FRESCO" ]; then WALL=fresco; else WALL=cosmic; fi

if [ ! -d "$B/cosmic" ]; then
  mkdir -p "$B/cosmic"
  for d in CosmicTheme.Light CosmicTheme.Light.Builder CosmicTheme.Dark CosmicTheme.Dark.Builder CosmicTheme.Mode CosmicTk CosmicPanel.Panel CosmicPanel.Dock CosmicTerm CosmicBackground CosmicBackground.Light; do
    [ ! -d "$C/com.system76.$d" ] || cp -a "$C/com.system76.$d" "$B/cosmic/"
  done
  for d in gtk-3.0 gtk-4.0 fresco; do [ ! -d "$HOME/.config/$d" ] || cp -a "$HOME/.config/$d" "$B/$d"; done
  for k in gtk-theme color-scheme font-name monospace-font-name icon-theme cursor-theme; do printf '%s=%s\n' $k "$(gsettings get org.gnome.desktop.interface $k)"; done > "$B/gsettings.txt"
  echo "$WALL" > "$B/wallpaper-by"
  echo "the current look is saved in $B"
fi
if [ ! -e "$B/dark-saved" ]; then           # versions up to 0.3.0 left dark mode alone: what it has now is the user's own
  for d in CosmicTheme.Dark CosmicTheme.Dark.Builder CosmicBackground.Dark; do
    rm -rf "$B/cosmic/com.system76.$d"; [ ! -d "$C/com.system76.$d" ] || cp -a "$C/com.system76.$d" "$B/cosmic/"
  done
  : > "$B/dark-saved"
fi
if [ "$SRC" != "$BASE" ]; then for f in nier-paper.ron nier-term.ron nier-paper-wallpaper.png apply.sh restore.sh; do cp "$SRC/$f" "$BASE/$f"; done; fi

# COSMIC reads a setting as soon as its file changes: write it aside, then move it into place
put() { mkdir -p "$C/$1/v1"; printf '%s' "$3" > "$C/$1/v1/.$2.tmp"; mv "$C/$1/v1/.$2.tmp" "$C/$1/v1/$2"; }
font() { printf '(\n    family: "%s",\n    weight: Normal,\n    stretch: Normal,\n    style: Normal,\n)' "$1"; }

cosmic-settings appearance import "$BASE/nier-paper.ron"
# Dark mode gets the very same theme, the game has no dark menu. Imported as a dark one it would get light buttons on light
# ground, so the light one is copied. COSMIC stores only what differs from the system's light theme: the rest comes from there.
in_dark_too() {
  local l=com.system76.CosmicTheme.Light$1 d=com.system76.CosmicTheme.Dark$1 v k f keys
  v=$(ls "$C/$l" | sort -V | tail -1)
  keys=$( { ls "$C/$l/$v"; ls "/usr/share/cosmic/$l/$v" 2>/dev/null || true; } | sort -u)
  mkdir -p "$C/$d/$v"
  for k in $keys; do
    f="$C/$l/$v/$k"; [ -f "$f" ] || f="/usr/share/cosmic/$l/$v/$k"
    cmp -s "$f" "$C/$d/$v/$k" || { cp "$f" "$C/$d/$v/.$k.tmp"; mv "$C/$d/$v/.$k.tmp" "$C/$d/$v/$k"; }
  done
}
in_dark_too .Builder; in_dark_too ""
put com.system76.CosmicTheme.Mode is_dark false
put com.system76.CosmicTk interface_font "$(font "JetBrainsMono Nerd Font")"       # the import does not carry fonts
put com.system76.CosmicTk monospace_font "$(font "JetBrainsMono Nerd Font Mono")"
for p in Panel Dock; do                     # flat, square, opaque; applets are left as they are
  put com.system76.CosmicPanel.$p border_radius 0
  put com.system76.CosmicPanel.$p opacity 1.0
done
put com.system76.CosmicPanel.Panel anchor_gap false
put com.system76.CosmicPanel.Panel margin 0

T=com.system76.CosmicTerm
put $T color_schemes_light "{
    1: $(cat "$BASE/nier-term.ron"),
}"
put $T syntax_theme_light '"NieR Paper"'
put $T font_name '"JetBrainsMono Nerd Font Mono"'
[ ! -f "$C/$T/v1/profiles" ] || sed -i 's/syntax_theme_light: "[^"]*"/syntax_theme_light: "NieR Paper"/' "$C/$T/v1/profiles"

if [ "$WALL" = fresco ]; then
  python3 - "$FRESCO" "$BASE/nier-paper-wallpaper.png" <<'PY'
import os, re, socket, sys
p, img = sys.argv[1:]; s = open(p).read()
head, sep, tail = s.partition("[wallpaper]\n"); body, nl, rest = tail.partition("\n[")
body = re.sub(r'(?m)^kind = .*$', 'kind = "image"', body); body = re.sub(r'(?m)^path = .*$', lambda m: f'path = "{img}"', body)
open(p, "w").write(head + sep + body + nl + rest)
try:                                        # ask the running daemon to use it
    c = socket.socket(socket.AF_UNIX); c.settimeout(5)
    c.connect(os.environ["XDG_RUNTIME_DIR"] + "/fresco/control.sock"); c.sendall(b'{"cmd":"apply"}\n'); c.recv(300)
except OSError: print("the wallpaper changes the next time Fresco starts")
PY
else for d in CosmicBackground CosmicBackground.Light CosmicBackground.Dark; do     # COSMIC 1.12 has one per mode, older ones only the first
  put com.system76.$d all "(
    output: \"all\",
    source: Path(\"$BASE/nier-paper-wallpaper.png\"),
    filter_by_theme: false,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)"
  put com.system76.$d same-on-all true
done; fi
echo "the NieR look is on; back to the old one: $BASE/restore.sh"
