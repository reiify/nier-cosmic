#!/bin/sh
# What can be updated: system packages (apt), Flatpak and Snap apps. Only looks, never changes anything, needs no password.
. "$(dirname "$0")/lib.sh"
T=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/nier-updates.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
# all three at once; Flatpak and Snap ask the network and may take a few seconds
{ command -v apt-get > /dev/null && { timeout 20 apt-get -s full-upgrade > "$T/apt" 2> /dev/null; echo $? > "$T/apt.rc"; }; } &
{ command -v flatpak > /dev/null && { timeout 10 flatpak remote-ls --updates --columns=name,version > "$T/flatpak" 2> /dev/null; echo $? > "$T/flatpak.rc"; }; } &
{ command -v snap > /dev/null && { timeout 10 snap refresh --list > "$T/snap" 2> /dev/null; echo $? > "$T/snap.rc"; }; } &
wait
count() { if [ "$1" = 0 ]; then echo "up to date"; elif [ "$1" = 1 ]; then echo "1 $2"; else echo "$1 $2s"; fi; }
when() { [ "$(date -d "@$1" +%F)" = "$(date +%F)" ] && date -d "@$1" '+today %H:%M' || date -d "@$1" '+%Y-%m-%d %H:%M'; }

# Inst name [old] (new origin, origin [arch])   /   Remv name [old]
: > "$T/pkgs"
if [ ! -f "$T/apt.rc" ]; then row "SYSTEM" "only apt is supported"
elif [ "$(cat "$T/apt.rc")" = 0 ]; then
  awk '/^Inst /{ old=""; if ($3 ~ /^\[/) { old=$3; gsub(/[][]/,"",old) } new=$0; sub(/^[^(]*\(/,"",new); sec=(new ~ /-security/) ? "S" : "-"; sub(/ .*/,"",new)
       print (old=="" ? "N" : "U") "\t" sec "\t" $2 "\t" old "\t" new } /^Remv /{ print "R\t-\t" $2 "\t\t" }' "$T/apt" > "$T/pkgs"
  n=$(grep -c '^[UN]' "$T/pkgs"); s=$(grep -c "^[UN]${TAB}S" "$T/pkgs"); r=$(grep -c '^R' "$T/pkgs")
  held=$(sed -n 's/.* and \([0-9]*\) not upgraded\.$/\1/p' "$T/apt")
  row "SYSTEM (APT)" "$(count "$n" package)$([ "$s" -gt 0 ] && echo ", $s security")"
  [ "$r" -gt 0 ] && row "WOULD REMOVE" "$(count "$r" package)"
  [ "${held:-0}" -gt 0 ] && row "HELD BACK" "$(count "$held" package)"
else row "SYSTEM (APT)" "apt reports a problem"; fi
if [ -f "$T/flatpak.rc" ]; then
  if [ "$(cat "$T/flatpak.rc")" = 0 ]; then row "FLATPAK" "$(count "$(grep -c . "$T/flatpak")" app)"; else row "FLATPAK" "no answer"; : > "$T/flatpak"; fi
fi
if [ -f "$T/snap.rc" ]; then
  # a table with a heading line, or one sentence when there is nothing
  if [ "$(cat "$T/snap.rc")" = 0 ]; then sed -n '/^Name /,$p' "$T/snap" | sed 1d > "$T/snaps"; row "SNAP" "$(count "$(grep -c . "$T/snaps")" app)"; else row "SNAP" "no answer"; fi
fi
lists=$(stat -c %Y /var/lib/apt/lists /var/lib/apt/lists/partial 2> /dev/null | sort -n | tail -1)
[ -n "$lists" ] && row "PACKAGE LISTS FROM" "$(when "$lists")"
last=$({ zcat -f /var/log/apt/history.log.1.gz 2> /dev/null; cat /var/log/apt/history.log 2> /dev/null; } | awk '/^Start-Date:/{d=$2" "$3} /^Upgrade:/{l=d} END{print l}')
[ -n "$last" ] && row "LAST SYSTEM UPDATE" "$(when "$(date -d "$last" +%s)")"
if [ -e /var/run/reboot-required ]; then row "RESTART" "needed to finish an update"; else row "RESTART" "not needed"; fi

[ -s "$T/pkgs" ] || [ -s "$T/flatpak" ] || [ -s "$T/snaps" ] || exit 0
blank
# security first, then by name; what would be removed is said at the top of the list
grep '^R' "$T/pkgs" | while IFS="$TAB" read -r _ _ name _; do row "$name" "REMOVED"; done
grep '^[UN]' "$T/pkgs" | sort -t "$TAB" -k2,2r -k3,3 | sed "s/${TAB}${TAB}/${TAB}-${TAB}/" | while IFS="$TAB" read -r kind sec name old new; do
  case "$kind" in N) v="$new  (new)" ;; *) v="$new  (now $old)" ;; esac
  row "$name$([ "$sec" = S ] && echo ' !')" "$v"
done
[ -s "$T/flatpak" ] && while IFS="$TAB" read -r name v; do row "$name" "flatpak  $v"; done < "$T/flatpak"
[ -s "$T/snaps" ] && while read -r name v _; do row "$name" "snap  $v"; done < "$T/snaps"
exit 0
