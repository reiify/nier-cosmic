#!/bin/sh
# Shows the login screen in a window, with a stand-in for greetd: nobody is logged in and nothing is installed or switched off.
# The password is "nier".   login/try.sh [language]
set -eu
S=$(cd "$(dirname "$(readlink -f "$0")")" && pwd); T=$(mktemp -d); G=""
trap '[ -z "$G" ] || kill $G 2>/dev/null; rm -rf "$T"' EXIT; trap 'exit 1' INT TERM
mkdir -p "$T/bin" "$T/home/.config" "$T/home/.local/state"
cp "$S/screen" "$T/"; ln -s "$S/../menu" "$T/menu"
[ ! -d "$HOME/.local/share/nier-cosmic/quickshell" ] || ln -s "$HOME/.local/share/nier-cosmic/quickshell" "$T/quickshell"
[ -z "${1:-}" ] || echo "$1" > "$T/lang"
mkdir -p "$T/home/.local/share"; ln -s "$HOME/.local/share/fonts" "$T/home/.local/share/fonts"
# what would act on this desktop only says so
printf '#!/bin/sh\necho "would run: systemctl $*" >&2\n' > "$T/bin/systemctl"
printf '#!/bin/sh\necho "COSMIC'"'"'s own login screen would come up now" >&2\n' > "$T/bin/cosmic-greeter"
chmod +x "$T/bin/"*
python3 "$S/greetd.py" "$T/greetd.sock" & G=$!
env -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_CACHE_HOME -u XDG_DATA_HOME HOME="$T/home" PATH="$T/bin:$PATH" GREETD_SOCK="$T/greetd.sock" \
  COSMIC_BACKEND=winit dbus-run-session -- cosmic-comp "$T/screen" 2>"$T/comp.log" || true
cat "$T/home/.local/state/nier-login.log" 2>/dev/null || true
