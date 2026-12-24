#!/bin/sh
# Gives COSMIC its login screen back:   sudo /usr/local/lib/nier-login/remove.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "This changes the login of the whole computer, so it needs sudo." >&2; exit 1; }
UNIT=/etc/systemd/system/cosmic-greeter.service.d
rm -f "$UNIT/nier-login.conf"; rmdir "$UNIT" 2>/dev/null || true
systemctl daemon-reload
# greetd still knows the old command until the next restart: it finds the folder gone and starts COSMIC's login screen
rm -rf /usr/local/lib/nier-login /usr/local/lib/nier-login.new /usr/local/lib/nier-login.old
rm -f /etc/greetd/nier-login.toml
echo "COSMIC's own login screen is back."
