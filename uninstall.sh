#!/bin/sh
# Takes everything back: dock, keys, menu and, if it was changed, COSMIC's look. Works without the repository's other files.
B="$HOME/.local/share/nier-cosmic"
[ -x "$B/menu/remove.sh" ] && sh "$B/menu/remove.sh"
if [ -d "$B/backup-original/cosmic" ] && [ -x "$B/restore.sh" ]; then
  if [ "${1:-}" = --yes ]; then r=y; else printf 'Put the look back that COSMIC had before the NieR theme? [y/N] '; read -r r || r=n; fi
  case "$r" in y|Y|yes) "$B/restore.sh" ;; esac
fi
[ ! -d /usr/local/lib/nier-login ] || echo "The login screen belongs to the whole computer and is still there. To take it off: sudo /usr/local/lib/nier-login/remove.sh"
echo "Left in $B: your tasks and settings (data), the saved look. Delete the folder if you do not need them."
