#!/bin/sh
# Runs a program with the desktop's own environment, without what nier-menu sets for the menu alone.
unset QT_QUICK_BACKEND QS_ICON_THEME FC_LANG
exec "$@"
