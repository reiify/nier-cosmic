#!/bin/sh
# open-dir.sh <path | @KIND> : opens a folder; @PICTURES and the like are looked up in the user's own names
case "$1" in @*) d=$(xdg-user-dir "${1#@}" 2>/dev/null) ;; *) d=$1 ;; esac
exec xdg-open "${d:-$HOME}"
