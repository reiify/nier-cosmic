#!/bin/sh
# Puts the NieR login screen in the place of COSMIC's:   sudo login/install.sh
# Needs the menu to be installed (./install.sh), whose Quickshell it copies: before the login nobody's home folder can be read.
#   /usr/local/lib/nier-login                                      the program
#   /etc/greetd/nier-login.toml                                    COSMIC's settings of greetd with another command
#   /etc/systemd/system/cosmic-greeter.service.d/nier-login.conf   greetd reads that file
# No file of COSMIC is changed; login/remove.sh deletes these again. Look at it first, without installing: login/try.sh
set -eu
SRC=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd); D=/usr/local/lib/nier-login; N=$D.new
CONF=/etc/greetd/cosmic-greeter.toml; OWN=/etc/greetd/nier-login.toml; UNIT=/etc/systemd/system/cosmic-greeter.service.d
die() { printf '%s\nNothing was changed.\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "This changes the login of the whole computer, so it needs: sudo login/install.sh"
WHO=${SUDO_USER:-}; [ -n "$WHO" ] && [ "$WHO" != root ] || die "Run it with sudo from the user who has the menu."
H=$(getent passwd "$WHO" | cut -d: -f6); B="$H/.local/share/nier-cosmic"
for c in cosmic-comp cosmic-greeter cosmic-greeter-start greetd python3 runuser; do command -v $c >/dev/null || die "$c was not found: this login screen replaces the one of COSMIC."; done
getent passwd cosmic-greeter >/dev/null || die "There is no user cosmic-greeter."
[ "$(systemctl show -P LoadState cosmic-greeter.service)" = loaded ] || die "There is no cosmic-greeter.service."
grep -q '^command = "cosmic-greeter-start"$' "$CONF" 2>/dev/null || die "$CONF is not as COSMIC ships it."

umask 022
rm -rf "$N"; mkdir -p "$N/fonts"; trap 'rm -rf "$N"' EXIT
if [ -x "$B/quickshell/bin/quickshell" ]; then cp -r "$B/quickshell" "$N/quickshell"; QS="$N/quickshell/bin/quickshell"
else QS=$(command -v quickshell || command -v qs) || die "Quickshell is missing: install the menu first, with ./install.sh"; fi
cp -r "$SRC/menu" "$N/menu"; rm -rf "$N/menu/scripts/__pycache__"
cp "$SRC/login/start" "$SRC/login/screen" "$SRC/login/remove.sh" "$N/"
# the font, which is mostly in the home folder too
for s in Regular Bold; do
  f=$(runuser -u "$WHO" -- env HOME="$H" fc-match -f '%{family}|%{file}' "JetBrainsMono Nerd Font:style=$s")
  case "$f" in *"JetBrainsMono Nerd Font"*"|"*) cp "${f##*|}" "$N/fonts/" ;; *) die "The font JetBrainsMono Nerd Font was not found." ;; esac
done
cat > "$N/fonts.conf" <<XML
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig><include ignore_missing="yes">/etc/fonts/fonts.conf</include><dir>$D/fonts</dir></fontconfig>
XML
sed -n 's/.*"lang":"\([A-Za-z-]*\)".*/\1/p' "$B/data/menu.json" 2>/dev/null > "$N/lang" || true
chown -R root:root "$N"; chmod -R u=rwX,go=rX "$N"; chmod 755 "$N/start" "$N/screen" "$N/remove.sh"
runuser -u cosmic-greeter -- "$QS" --version >/dev/null 2>&1 || die "Quickshell does not run for the user cosmic-greeter."
runuser -u cosmic-greeter -- python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' "$N/menu/scripts/greet.py" || die "The login helper cannot be read by the user cosmic-greeter."

rm -rf "$D.old"; [ ! -d "$D" ] || mv "$D" "$D.old"
mv "$N" "$D"; trap - EXIT; rm -rf "$D.old"
# should the folder be gone one day, COSMIC's own login screen comes up
sed "s|^command = .*|command = \"sh -c 'test -x $D/start \&\& exec $D/start; exec cosmic-greeter-start'\"|" "$CONF" > "$OWN.new"; mv "$OWN.new" "$OWN"
mkdir -p "$UNIT"
printf '# NieR login screen; back to COSMIC'"'"'s: sudo %s/remove.sh\n[Service]\nExecStart=\nExecStart=greetd --config %s\n' "$D" "$OWN" > "$UNIT/nier-login.conf"
systemctl daemon-reload
echo "The NieR login screen is installed. It appears after the next restart of the computer."
echo "F8 there brings up COSMIC's own. To take it off again: sudo $D/remove.sh"
