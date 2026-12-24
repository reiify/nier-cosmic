#!/bin/sh
# NieR for COSMIC: installs the menu and, as you choose, the dock, the keys and the theme, for the current user only.
#   ./install.sh            asks about each part
#   ./install.sh --all      everything, no questions
#   ./install.sh --menu [--dock] [--notify] [--clip] [--lock] [--key] [--launcher] [--theme]     only these, no questions
#     --key       Super+N opens the menu            --launcher  Super and Super+/ open it instead of COSMIC's launcher
# Run it again to update. ./uninstall.sh takes everything back.
set -eu
SRC=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); B="$HOME/.local/share/nier-cosmic"
ASK=1 DOCK=0 NOTIFY=0 CLIP=0 LOCK=0 KEY=0 LAUNCHER=0 THEME=0
for a in "$@"; do case "$a" in
  --all) ASK=0 DOCK=1 NOTIFY=1 CLIP=1 LOCK=1 KEY=1 LAUNCHER=1 THEME=1 ;; --menu) ASK=0 ;; --dock) ASK=0 DOCK=1 ;; --notify) ASK=0 NOTIFY=1 ;; --clip) ASK=0 CLIP=1 ;; --lock) ASK=0 LOCK=1 ;; --key) ASK=0 KEY=1 ;;
  --launcher) ASK=0 LAUNCHER=1 ;; --theme) ASK=0 THEME=1 ;; *) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; [ "$a" = --help ] && exit 0; exit 2 ;; esac; done
say() { printf '\n:: %s\n' "$*"; }
die() { printf '\n%s\n' "$*" >&2; exit 1; }
ask() { [ $ASK = 1 ] || return 0; printf '%s [y/N] ' "$1"; read -r r || r=n; case "$r" in y|Y|yes) return 0 ;; *) return 1 ;; esac; }

say "checking the system"
[ "$(id -u)" != 0 ] || die "Run this as your own user, not as root."
command -v cosmic-settings >/dev/null || die "This is made for the COSMIC desktop, which was not found."
command -v python3 >/dev/null || die "Python 3 is needed."
if ! fc-list | grep -qi 'JetBrainsMono Nerd Font'; then
  if ask "The font JetBrainsMono Nerd Font is missing. Download it (7 MB, github.com/ryanoasis/nerd-fonts) into ~/.local/share/fonts?"; then
    T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
    curl -fL --progress-bar https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz -o "$T/font.tar.xz"
    mkdir -p "$HOME/.local/share/fonts/JetBrainsMonoNerdFont"; tar -xJf "$T/font.tar.xz" -C "$HOME/.local/share/fonts/JetBrainsMonoNerdFont"; fc-cache -f
  else die "The menu draws its text and signs with that font. Install it and run this again."; fi
fi

# Quickshell 0.3 or newer: the distribution's own, or the bundle of this project (packaging/), checked against bundle.lock
new_enough() { v=$("$1" --version 2>/dev/null | sed -n 's/^[Qq]uickshell \([0-9]*\)\.\([0-9]*\).*/\1 \2/p' | head -1); [ -n "$v" ] && { set -- $v; [ "$1" -gt 0 ] || [ "$2" -ge 3 ]; }; }
own=""; for q in quickshell qs; do if p=$(command -v $q) && new_enough "$p"; then own=$p; break; fi; done
. "$SRC/bundle.lock"; NEW=0
if [ -n "$own" ]; then echo "Quickshell: $own"
elif [ "$(cat "$B/quickshell/.archive" 2>/dev/null)" = "$SHA256" ]; then echo "Quickshell: bundled, up to date"
else
  [ "$(uname -m)" = x86_64 ] || die "There is a Quickshell bundle for x86_64 only. Install Quickshell 0.3 or newer for your system (quickshell.org) and run this again."
  ask "This system has no Quickshell 0.3, which draws the menu. Download it with its Qt files ($SIZE, $UNPACKED unpacked)?" || die "Without Quickshell the menu cannot run."
  W=$(mktemp -d "$HOME/.cache/nier-cosmic.XXXXXX" 2>/dev/null || mktemp -d); trap 'rm -rf "$W" ${T:+"$T"}' EXIT
  if [ -f "$SRC/packaging/out/$ARCHIVE" ]; then cp "$SRC/packaging/out/$ARCHIVE" "$W/"; else curl -fL --progress-bar "$URL/$ARCHIVE" -o "$W/$ARCHIVE"; fi
  echo "$SHA256  $W/$ARCHIVE" | sha256sum -c --quiet - || die "The download is damaged or not the expected file. Nothing was changed."
  tar -xJf "$W/$ARCHIVE" -C "$W"
  "$W/quickshell/bin/quickshell" --version >/dev/null 2>"$W/err" || die "The bundled Quickshell does not run here: $(head -3 "$W/err")
It needs Ubuntu 24.04 or something newer. Otherwise install Quickshell 0.3 for your system (quickshell.org) and run this again."
  echo "$SHA256" > "$W/quickshell/.archive"
  mkdir -p "$B"; rm -rf "$B/quickshell.old"; [ ! -d "$B/quickshell" ] || mv "$B/quickshell" "$B/quickshell.old"
  mv "$W/quickshell" "$B/quickshell"; rm -rf "$B/quickshell.old"; echo "Quickshell: bundled"; NEW=1
fi

say "menu"
"$SRC/menu/install.sh"
M="$B/menu"
if [ $NEW = 1 ]; then          # a menu that is running still uses the old program
  if systemctl --user -q is-active nier-menu.service 2>/dev/null; then systemctl --user restart nier-menu.service; else "$M/nier-menu" quit >/dev/null 2>&1 || true; fi
fi
if [ -d "$B/nix" ]; then       # early versions took Quickshell from Nix
  rm -f "$B/nix/quickshell" "$B/nix/mesa" "$B/nix/nixpkgs-rev"; rmdir "$B/nix" 2>/dev/null || true
  echo "Nix is no longer used by the menu."
fi
if [ $DOCK = 1 ] || { [ $ASK = 1 ] && ask "Use the NieR dock instead of COSMIC's? (the menu then starts at login)"; }; then "$M/nier-menu" dock on; fi
if [ $NOTIFY = 1 ] || { [ $ASK = 1 ] && ask "Show notifications as NieR cards instead of COSMIC's? (COSMIC's panel restarts once now and at every login)"; }; then "$M/nier-menu" notify on; fi
if [ $CLIP = 1 ] || { [ $ASK = 1 ] && ask "Keep a history of what you copy, in memory only, and open it with Super+V? (a shortcut that has Super+V now is put aside)"; }; then "$M/nier-menu" clip on; fi
# an update also reaches the lock screen that is in use
if [ $LOCK = 1 ] || grep -qs nier-cosmic "$HOME/.local/bin/cosmic-greeter" || { [ $ASK = 1 ] && ask "Use the NieR lock screen instead of COSMIC's? (COSMIC's stays behind it, should it fail)"; }; then "$M/nier-menu" lock on || true; fi
if [ $KEY = 1 ] || { [ $ASK = 1 ] && ask "Open the menu with Super+N?"; }; then python3 "$M/shortcut.py" add || true; fi
if [ $LAUNCHER = 1 ] || { [ $ASK = 1 ] && ask "Open it with Super instead of COSMIC's launcher?"; }; then python3 "$M/launcher.py" on || true; fi
if [ $THEME = 1 ] || { [ $ASK = 1 ] && ask "Give COSMIC the NieR colours, fonts and wallpaper? (light; the current look is saved first)"; }; then say "theme"; "$SRC/theme/apply.sh"; fi
if [ -d /usr/local/lib/nier-login ]; then say "the login screen is updated on its own: sudo $SRC/login/install.sh"
elif [ $ASK = 1 ]; then say "there is a login screen too, for the whole computer. To look at it: $SRC/login/try.sh   to install it: sudo $SRC/login/install.sh"; fi
say "done. Open \"NieR Menu\" from the applications, or run $M/nier-menu"
