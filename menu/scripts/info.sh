#!/bin/sh
# usage: info.sh <topic> [arg]   prints rows (see lib.sh). Based on NierProjectLinux (MIT), adapted to COSMIC.
. "$(dirname "$0")/lib.sh"
topic="$1"; arg="$2"
C="$HOME/.config/cosmic"
human() { awk -v s="$1" 'BEGIN{split("B KiB MiB GiB TiB",u," ");i=1;while(s>=1024&&i<5){s/=1024;i++}printf "%.1f %s",s,u[i]}'; }
# @PICTURES and the like: the folder of that kind, whatever its name in the user's language
folder() { case "$1" in @*) xdg-user-dir "${1#@}" 2>/dev/null || echo "$HOME" ;; *) echo "$1" ;; esac; }
case "$topic" in
nowplaying)
  p=$(playerctl -l 2>/dev/null | head -1)
  if [ -n "$p" ]; then
    row "PLAYER" "$p"
    row "STATUS" "$(playerctl status 2>/dev/null)"
    row "TITLE" "$(playerctl metadata title 2>/dev/null)"
    row "ARTIST" "$(playerctl metadata artist 2>/dev/null)"
    row "ALBUM" "$(playerctl metadata album 2>/dev/null)"
  else row "NOTHING PLAYING" ""; fi
  ;;
gamelib)
  n=0
  dir=$(readlink -f "$HOME/.local/share/Steam/steamapps" 2>/dev/null)
  [ -d "$dir" ] || dir=$(readlink -f "$HOME/.steam/steam/steamapps" 2>/dev/null)
  [ -d "$dir" ] && for f in "$dir"/appmanifest_*.acf; do
    [ -f "$f" ] || continue
    name=$(grep -m1 '"name"' "$f" | sed 's/.*"name"[^"]*"\(.*\)".*/\1/')
    case "$name" in Proton*|Steam\ Linux\ Runtime*|Steamworks*) continue ;; esac
    id=$(basename "$f" .acf); id=${id#appmanifest_}
    row "$name" "Steam" "" "steam steam://rungameid/$id"; n=$((n+1))
  done
  [ -d "$HOME/Games" ] && for g in "$HOME/Games"/*; do [ -e "$g" ] && { row "$(basename "$g")" "Games folder" "" "xdg-open $(q "$g")"; n=$((n+1)); }; done
  [ "$n" = 0 ] && { row "NO GAMES FOUND" ""; row "LOOKED IN" "Steam library, ~/Games"; }
  ;;
todo)
  [ -f "$D/todo.txt" ] || : > "$D/todo.txt"
  n=0; open=0
  while IFS= read -r l; do
    n=$((n+1))
    case "$l" in "[x] "*) st="DONE";; *) st="TO DO"; open=$((open+1));; esac
    row "${l#??? }" "$st" "" "sh $(q "$(dirname "$0")/todo.sh") toggle $n"
  done < "$D/todo.txt"
  [ "$n" = 0 ] && row "NO ACTIVE TASKS" ""
  ;;
recent)
  find "$HOME" -mindepth 1 -maxdepth 5 -xdev \( -name '.*' -o -name node_modules -o -name backups \) -prune -o -type f -printf '%T@\t%p\n' 2>/dev/null | sort -rn | head -14 | while IFS="$(printf '\t')" read -r t f; do
    row "$(basename "$f")" "$(date -d "@${t%.*}" '+%m-%d %H:%M')" "" "xdg-open $(q "$f")"; done
  ;;
places)
  { for k in DESKTOP DOCUMENTS DOWNLOAD MUSIC PICTURES VIDEOS PUBLICSHARE TEMPLATES; do folder "@$k"; done; echo "$HOME/Projects"; echo "$HOME/Notes"; } | awk '!s[$0]++' | while IFS= read -r d; do
    [ -d "$d" ] && [ "$d" != "$HOME" ] && row "$(basename "$d")" "$(ls -A "$d" | wc -l) items" "" "xdg-open $(q "$d")"
  done
  ;;
external)
  lsblk -rno NAME,SIZE,RM,MOUNTPOINT,FSTYPE | awk '$4 ~ /^\/(run\/media|mnt|media)/ || ($3==1 && $5!="") {printf "%s\t%s %s %s\t\t\n",$1,$2,$5,$4}' | head -12 | grep . || row "NO EXTERNAL STORAGE" ""
  ;;
trash)
  t="$HOME/.local/share/Trash/files"; [ -d "$t" ] || { row "EMPTY" ""; exit; }
  row "ITEMS" "$(ls -A "$t" | wc -l)"
  row "SIZE" "$(du -sh "$t" 2>/dev/null | cut -f1)"
  blank
  ls -At "$t" | head -12 | while IFS= read -r f; do row "$f" "$(du -sh "$t/$f" | cut -f1)"; done
  ;;
compressed)
  find "$(folder @DOWNLOAD)" "$(folder @DOCUMENTS)" "$(folder @DESKTOP)" -maxdepth 2 -type f \( -name '*.zip' -o -name '*.tar*' -o -name '*.7z' -o -name '*.gz' -o -name '*.xz' -o -name '*.zst' -o -name '*.rar' \) -printf '%T@\t%s\t%p\n' 2>/dev/null | sort -rn | head -14 | while IFS="$(printf '\t')" read -r t s f; do
    row "$(basename "$f")" "$(human "$s")" "" "xdg-open $(q "$f")"; done | grep . || row "NO ARCHIVES FOUND" ""
  ;;
wifi)
  row "RADIO" "$(nmcli radio wifi)"
  # --rescan no: read NetworkManager's cached list (it rescans in the background); a list older than 30 s would
  # otherwise make nmcli wait ~11 s for a fresh scan on every refresh. "Rescan Networks" scans on demand.
  c=$(nmcli -t -f ACTIVE,SSID dev wifi list --rescan no 2>/dev/null | awk -F: '$1=="yes"{print $2; exit}')
  row "CONNECTED TO" "${c:-none}"
  blank
  # SSID goes last (it may contain colons); clicking a row connects, asking for the password in the themed terminal if needed
  nmcli --escape no -t -f SIGNAL,SECURITY,SSID dev wifi list --rescan no 2>/dev/null | awk -F: '{ssid=$3; for(i=4;i<=NF;i++) ssid=ssid":"$i; if(ssid=="") next; if(seen[ssid]++) next
    q=ssid; gsub(/\047/,"\047\\\047\047",q)
    printf "%s\t%s\t%s\tterm:nmcli --ask dev wifi connect \047%s\047; echo; printf \"press Enter\"; read -r _\n",ssid,$2==""?"open":$2,$1,q}' | head -12
  ;;
bluetooth)
  p=$(bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2}')
  row "POWER" "${p:-unavailable}"
  row "DISCOVERABLE" "$(bluetoothctl show 2>/dev/null | awk '/Discoverable:/{print $2}')"
  blank
  bluetoothctl devices 2>/dev/null | while read -r _ mac name; do
    st=$(bluetoothctl info "$mac" 2>/dev/null | awk '/Connected:/{print $2}')
    if [ "$st" = yes ]; then row "$name" "CONNECTED" "" "bluetoothctl disconnect $mac"; else row "$name" "paired" "" "bluetoothctl connect $mac"; fi
  done
  ;;
ethernet)
  nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status | awk -F: '$2=="ethernet" && $3!~/unmanaged/ {printf "%s\t%s %s\t\t\n",$1,$3,$4}'
  for d in /sys/class/net/*; do [ "$(cat "$d/type" 2>/dev/null)" = 1 ] && [ -d "$d/device" ] && [ ! -d "$d/wireless" ] && row "SPEED" "${d##*/}  $(cat "$d/speed" 2>/dev/null) Mb/s"; done
  ;;
vpn)
  v=$(nmcli -t -f NAME,TYPE,DEVICE con show --active | awk -F: '$2~/vpn|wireguard/ {printf "%s\t%s\t\t\n",$1,$2}')
  [ -n "$v" ] && printf '%s\n' "$v" || row "NO ACTIVE VPN" ""
  blank; row "SAVED PROFILES" "$(nmcli -t -f TYPE con show | grep -cE 'vpn|wireguard')"
  ;;
netmon)
  # the rate since the last refresh (state in the runtime dir), instead of sleeping a second every time;
  # only the first look (or one after a long pause) takes a 1 s sample
  st="${XDG_RUNTIME_DIR:-/tmp}/nier-menu-netmon"
  cnt() { awk '/:/ && $1!~/lo:|docker|br-|veth/ {rx+=$2; tx+=$10} END{print rx, tx}' /proc/net/dev; }
  now=$(date +%s%N); b=$(cnt)
  prev=$(cat "$st" 2>/dev/null)
  set -- $prev
  if [ $# -ne 3 ] || [ $(( (now - $1) / 1000000 )) -gt 10000 ] || [ $(( (now - $1) / 1000000 )) -lt 200 ]; then
    a=$(cnt); t0=$(date +%s%N); sleep 1; now=$(date +%s%N); b=$(cnt)
  else
    t0=$1; a="$2 $3"
  fi
  printf '%s %s\n' "$now" "$b" > "$st"
  ms=$(( (now - t0) / 1000000 )); [ "$ms" -lt 1 ] && ms=1
  set -- $a $b
  row "DOWNLOAD" "$(human $(( ($3 - $1) * 1000 / ms )))/s"
  row "UPLOAD" "$(human $(( ($4 - $2) * 1000 / ms )))/s"
  row "TOTAL DOWN" "$(human $3)"
  row "TOTAL UP" "$(human $4)"
  ;;
connstatus)
  row "STATE" "$(nmcli -t -f STATE general)"
  row "CONNECTIVITY" "$(nmcli -t -f CONNECTIVITY general)"
  nmcli -t -f NAME,DEVICE,TYPE con show --active | grep -v -E 'docker|br-|lo$' | awk -F: '{printf "%s\t%s (%s)\t\t\n",$1,$2,$3}'
  row "GATEWAY" "$(ip route | awk '/default/{print $3; exit}')"
  ;;
ip)
  ip -4 -br addr | grep -v -E '^(lo|docker|br-|veth)' | awk '{printf "%s\t%s\t\t\n",$1,$3}'
  row "GATEWAY" "$(ip route | awk '/default/{print $3; exit}')"
  ;;
dns)
  resolvectl status 2>/dev/null | awk '/Current DNS Server:/{print "CURRENT\t"$4"\t\t"} /DNS Servers:/{sub(/.*DNS Servers: /,""); print "SERVERS\t"$0"\t\t"} /DNS Domain:/{sub(/.*DNS Domain: /,""); print "DOMAIN\t"$0"\t\t"}' | awk '!s[$0]++' | head -8
  grep -m3 nameserver /etc/resolv.conf | awk '{printf "RESOLV.CONF\t%s\t\t\n",$2}'
  ;;
firewall)
  row "UFW SERVICE" "$(systemctl is-active ufw 2>/dev/null)"
  row "NFTABLES SERVICE" "$(systemctl is-active nftables 2>/dev/null)"
  ;;
nearby)
  ip -4 neigh | grep -v -E 'FAILED|docker' | awk '{printf "%s\t%s %s\t\t\n",$1,$5,$6}' | head -14 | grep . || row "NO DEVICES SEEN" ""
  ;;
datausage)
  awk '/:/ && $1!~/lo:/ {gsub(":","",$1); printf "%s %s %s\n",$1,$2,$10}' /proc/net/dev | while read -r i rx tx; do [ "$rx" -gt 0 ] && row "$i" "↓ $(human $rx)  ↑ $(human $tx)"; done
  ;;
theme)
  row "COLOR SCHEME" "$(gsettings get org.gnome.desktop.interface color-scheme | tr -d "'")"
  row "GTK THEME" "$(gsettings get org.gnome.desktop.interface gtk-theme | tr -d "'")"
  ;;
fonts)
  row "UI FONT" "$(gsettings get org.gnome.desktop.interface font-name | tr -d "'")"
  row "MONO FONT" "$(gsettings get org.gnome.desktop.interface monospace-font-name | tr -d "'")"
  row "FAMILIES INSTALLED" "$(fc-list : family | sort -u | wc -l)"
  ;;
audio)
  v=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
  if [ -n "$v" ]; then p=$(echo "$v" | awk '{printf "%d",$2*100}'); row "VOLUME" "${p}%$(echo "$v" | grep -q MUTED && echo ' (muted)')" "$p"; else row "VOLUME" "no default output"; fi
  row "OUTPUT" "$(pactl get-default-sink 2>/dev/null)"
  blank
  pactl list short sinks 2>/dev/null | awk '{print $2}' | while IFS= read -r k; do row "$k" "" "" "pactl set-default-sink $(q "$k")"; done
  ;;
mic)
  p=$(pactl get-source-volume @DEFAULT_SOURCE@ 2>/dev/null | grep -o '[0-9]*%' | head -1 | tr -d %)
  if [ -n "$p" ]; then m=$(pactl get-source-mute @DEFAULT_SOURCE@ | awk '{print $2}'); row "INPUT VOLUME" "${p}%$([ "$m" = yes ] && echo ' (muted)')" "$p"; else row "INPUT" "no input device"; fi
  row "DEVICE" "$(pactl get-default-source 2>/dev/null)"
  python3 -I "$(dirname "$0")/status.py" users 2>/dev/null | while IFS="$TAB" read -r k n; do
    if [ "$k" = mic ]; then row "MICROPHONE IN USE BY" "$n"; else row "CAMERA IN USE BY" "$n"; fi; done
  ;;
battery)
  b=$(upower -e 2>/dev/null | grep -i battery | head -1)
  if [ -n "$b" ]; then upower -i "$b" | awk '/state:|percentage:|time to|capacity:/{sub(/^ +/,""); sub(/: +/,"\t"); print $0"\t\t"}'; else row "BATTERY" "none (desktop machine)"; row "AC POWER" "online"; fi
  ;;
printers)
  if command -v lpstat >/dev/null; then lpstat -p 2>/dev/null | awk '/^printer/{printf "%s\t%s\t\t\n",$2,($3=="is"?$4:$3)}' | tr -d . | grep . || row "NO PRINTERS" ""; else row "PRINTING" "CUPS is not installed"; fi
  ;;
usb)
  lsusb | sed 's/Bus \([0-9]*\) Device \([0-9]*\): ID \([0-9a-f:]*\) /\1:\2\t\3  /' | awk -F'\t' '{printf "%s\t%s\t\t\n",$1,$2}' | head -14
  ;;
language)
  localectl status 2>/dev/null | sed 's/^ *//' | awk -F': ' 'NF>1 {printf "%s\t%s\t\t\n",toupper($1),$2}'
  ;;
datetime)
  timedatectl 2>/dev/null | sed 's/^ *//' | awk -F': ' 'NF>1 {printf "%s\t%s\t\t\n",toupper($1),$2}' | head -9
  ;;
session)
  loginctl list-sessions --no-legend 2>/dev/null | awk '{printf "SESSION %s\t%s %s %s\t\t\n",$1,$3,$4,$5}'
  row "THIS SESSION" "${XDG_SESSION_ID:-$(loginctl | awk 'NR==2{print $1}')} / ${XDG_SESSION_TYPE:-wayland}"
  row "DESKTOP" "${XDG_CURRENT_DESKTOP:-unknown}"
  row "DISPLAY MANAGER" "$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service)"
  ;;
notes)
  dir="$HOME/Notes"; [ -d "$dir" ] || { row "NO NOTES YET" ""; exit; }
  row "FOLDER" "$dir"
  row "FILES" "$(find "$dir" -maxdepth 2 -type f | wc -l)"
  blank
  ls -t "$dir" | head -14 | while IFS= read -r f; do row "$f" "$(date -r "$dir/$f" '+%Y-%m-%d %H:%M')" "" "cosmic-edit $(q "$dir/$f")"; done
  ;;
dir)
  p=$(folder "$arg"); [ -d "$p" ] || { row "NO SUCH FOLDER" "$p"; exit; }
  row "FOLDER" "$p"
  row "ITEMS" "$(ls -A "$p" | wc -l)"
  blank
  # newest first; a click opens the file or folder in its application
  ls -t "$p" | head -14 | while IFS= read -r f; do row "$f" "$(date -r "$p/$f" '+%Y-%m-%d')" "" "xdg-open $(q "$p/$f")"; done
  ;;
wallpaper)
  row "MANAGED BY" "$(pgrep -x frescod >/dev/null && echo Fresco || echo COSMIC)"
  f=$(sed -n '/^\[wallpaper\]/,/^\[a/s/^path = "\(.*\)"/\1/p' "$HOME/.config/fresco/config.toml" 2>/dev/null)
  [ -n "$f" ] && row "FILE" "$(basename "$f")" "" "xdg-open $(q "$f")"
  ;;
binds)
  python3 -I - "$C/com.system76.CosmicSettings.Shortcuts/v1/custom" <<'PY'
import re, sys
try: t = open(sys.argv[1], encoding="utf-8").read()
except OSError: t = ""
n = 0
for m in re.finditer(r'\(\s*modifiers:\s*\[(.*?)\],(.*?)\):\s*(\w+(?:\((?:[^()]|\([^()]*\))*\))?)', t, re.S):
    mods = re.findall(r'\w+', m[1]); key = re.search(r'key:\s*"([^"]*)"', m[2]); d = re.search(r'description:\s*Some\("([^"]*)"\)', m[2])
    keys = " + ".join(mods + ([key[1].upper()] if key else []))
    print("%s\t%s" % (keys, " ".join((d[1] if d else m[3]).split()).replace("\t", " "))); n += 1
print("OWN SHORTCUTS\t%d" % n)
PY
  ;;
startup)
  for f in "$HOME/.config/autostart"/*.desktop; do
    [ -e "$f" ] && row "$(sed -n 's/^Name=//p' "$f" | head -1)" "$(grep -qiE '^(Hidden=true|X-GNOME-Autostart-enabled=false)' "$f" && echo off || echo on)"
  done | grep . || row "NO STARTUP APPS" ""
  ;;
defaults)
  for t in "BROWSER|x-scheme-handler/https" "FILES|inode/directory" "TEXT|text/plain" "IMAGES|image/png" "VIDEO|video/mp4" "MUSIC|audio/mpeg" "PDF|application/pdf"; do
    row "${t%%|*}" "$(xdg-mime query default "${t#*|}" 2>/dev/null | sed 's/\.desktop$//')"
  done
  ;;
display)
  cosmic-randr list 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | awk '
    /^[A-Za-z].*\((enabled|disabled)\)/{n=$1; print n"\t"$2"\t\t"} /Model:/{sub(/.*Model: /,""); print "  MODEL\t"$0"\t\t"} /Scale:/{print "  SCALE\t"$2"\t\t"}
    /\(current\)/{print "  MODE\t"$1" @ "int($3+.5)" Hz\t\t"}'
  ;;
power)
  command -v system76-power >/dev/null || row "PROFILE" "$(powerprofilesctl get 2>/dev/null || echo unknown)"
  system76-power profile 2>/dev/null | awk -F': ' '/Power Profile/{print "PROFILE\t"$2"\t\t"} /^CPU/{print "CPU\t"$2"\t\t"}'
  row "CPU GOVERNOR" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
  command -v system76-power >/dev/null && row "GRAPHICS" "$(system76-power graphics 2>/dev/null)"
  ;;
input)
  awk -F'"' '/^N: Name=/{print $2}' /proc/bus/input/devices | grep -viE 'button|lid|video bus|hdmi|headphone|mic|speaker|hotkeys|HDA|WMI' | awk '!s[$0]++{printf "%s\t\t\t\n",$0}' | head -12
  ;;
*) row "UNKNOWN TOPIC" "$topic" ;;
esac
