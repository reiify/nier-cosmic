# Contributing

Reports and changes are welcome. For a problem, please say which distribution and COSMIC version you use
(`cosmic-settings --version`, `cosmic-comp --version` or your package manager), how many monitors, and add the output of
`journalctl --user -u nier-menu.service -n 50`.

To try a change: edit the files in `menu/`, run `menu/install.sh`; the running menu reloads by itself.

- `menu/Pages.qml` holds the tabs and entries, `menu/Panes.qml` what each entry shows and its buttons.
- `menu/scripts/` prints the rows of the panels: `key<TAB>value[<TAB>percent[<TAB>click command]]`. Text that comes from
  outside goes through `row`, and through `q` when it ends up in a click command.
- `menu/scripts/windows.py` talks to COSMIC about windows. It needs nothing but Python.
- `menu/scripts/status.py` tells the status line about battery, network, sound and camera. It waits for events; please no polling.
- `menu/scripts/clipboard.py` keeps the clipboard history; it and `windows.py` speak Wayland through `wire.py`.
- `menu/scripts/notify.py` is the notification service and `tray.py` the one for tray icons, both on `bus.py`, which speaks D-Bus
  in plain Python. Try changes to them on a bus of its own
  (`dbus-run-session`), not on the desktop you work on.
- `menu/greeter.qml` is the login screen; `menu/scripts/greet.py` talks to greetd for it, and `login/screen` starts it and falls back to
  COSMIC's own. `login/try.sh` shows it in a window with a stand-in for greetd (`login/greetd.py`): never try a change on the real
  login first.
- `menu/locker.qml` is the lock screen, with the same `LoginScreen.qml`. `menu/scripts/lock.py` decides when to lock and asks PAM. Its
  rule: the file `cosmic-greeter-<session>.lock` is there from before the lock until the password was right, so that whatever
  breaks ends in COSMIC's own lock screen. Try changes in a nested COSMIC with a bus of its own (`DBUS_SYSTEM_BUS_ADDRESS`), not on your session.
- Programs are started through `Panes.host(...)`, so that they do not inherit the environment Quickshell needs.
- An entry or button that needs a program which may be missing gets `need`.
- Texts are English in the source and go through `Tr.t("...")`, or `Tr.row(...)` when a script prints them. `menu/i18n/check.py`
  tells which translations are missing.
- No pictures, sounds or fonts from the game.

Before sending a change, run what the checks run: `sh -n` on the shell scripts and `python3 -m py_compile` on the Python files.
