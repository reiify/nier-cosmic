# NieR for COSMIC

A launcher menu, a dock and a theme for the [COSMIC desktop](https://system76.com/cosmic), in the style of the menu
screens of *NieR: Automata*. COSMIC stays what it is: this runs on top of it, for your user only, and comes off again
with one command.

[Русский](README.ru.md)

![The menu over everything](docs/screenshots/menu.png)

| Beside the windows | The dock |
|---|---|
| ![The menu with a window in its frame](docs/screenshots/side.png) | ![The dock](docs/screenshots/dock.png) |

## What it does

- **Menu.** Ten tabs with your applications by category, files, network, sound, power, updates, COSMIC's settings pages and
  the open windows. Entries that need a program you do not have are left out.
- **Status line.** Beside the clock: keyboard layout, network, volume, battery, and in red when a program uses the microphone or
  a camera. A click switches the layout or opens the page about it, the wheel over the volume changes it. With the menu closed
  the dock shows time, layout, date and battery.
- **Search.** Start typing: applications, entries, windows. `12*(3+4)` and `10 km to mi` calculate, `> command` runs in a
  terminal.
- **Beside the windows.** The menu can stay on screen while maximized windows fill the frame on its right.
- **Any number of monitors.** On the one in use, or on all of them.
- **Ten languages.** English, Russian, Japanese, Korean, Chinese (simplified and traditional), Spanish, French, Italian and
  German; the system's, or one you pick. In Japanese the tabs stay English, as in the game.
- **Dock.** Kept and open apps, a list of windows on right click, all icons in the game's one warm tone. It gives way to
  windows and to the menu beside them, and comes back when the pointer reaches the bottom edge.
- **Notifications.** Cards like the game's message windows instead of COSMIC's, with the buttons the programs offer, and a
  list of the missed ones in the menu under Communication.
- **Clipboard history.** <kbd>Super</kbd>+<kbd>V</kbd> lists the last 50 things you copied: text, files, pictures. Pick one and
  it is in the clipboard again.
- **Theme.** Colours, fonts, terminal colours and a wallpaper for COSMIC itself. Your current look is saved first.
- **Lock screen and login screen.** If you want them, in place of COSMIC's: see [below](#lock-screen).

For the terminal in the same style there is [nier-fastfetch](https://github.com/reiify/nier-fastfetch): fastfetch with the YoRHa
emblem.

## Requirements

- COSMIC. Made and tested on **Pop!_OS 24.04 with COSMIC 1.12**; other distributions with COSMIC should work but are untested.
- Python 3, and [JetBrainsMono Nerd Font](https://github.com/ryanoasis/nerd-fonts) (the installer offers to download it).
- [Quickshell](https://quickshell.org) 0.3 or newer. If your distribution has none, as Pop!_OS and Ubuntu 24.04, the
  installer offers to download a bundle made for this project (26 MB, 98 MB unpacked, x86_64). It holds Quickshell
  and the parts of Qt it needs, goes into your home folder and is built by [packaging/](packaging/).
- Any monitor from 1280 × 720, counted after scaling. On small ones tabs shrink to their signs, and beside the windows the
  list and the panel take turns.
- In use: about 190 MB of memory, next to no processor time.

## Install

```sh
git clone https://github.com/reiify/nier-cosmic.git
cd nier-cosmic
./install.sh
```

It asks before each part: dock, notifications, clipboard history, lock screen, shortcuts, theme. `./install.sh --all` takes everything without asking,
`./install.sh --help` lists the rest. It never needs your password; only the [login screen](#login-screen) does. Run it again to update.

## Use

| Key | |
|---|---|
| <kbd>Super</kbd>+<kbd>N</kbd> | open and close (and <kbd>Super</kbd>, if you chose so) |
| <kbd>←</kbd> <kbd>→</kbd> / <kbd>↑</kbd> <kbd>↓</kbd> | tabs / entries |
| <kbd>Enter</kbd> | to the buttons of an entry, then press one |
| <kbd>Esc</kbd> | back, then close |
| any letter | search |
| <kbd>Super</kbd>+<kbd>V</kbd> | clipboard history, if you chose it; <kbd>Delete</kbd> takes an entry out |

**All Monitors** and **Windows on the Right** are switches at the top right of the menu. **Arrange** hides and orders entries.
In the dock a click starts an app or brings its window forward, the middle button opens a new window, the right button shows
its windows and keeps or removes it.

The same from a terminal, with `~/.local/share/nier-cosmic/menu/nier-menu`:

```
toggle | open | close | go "Tab/Name" | status | quit
all on|off               the menu on every monitor, or only on one
side on|off              the menu beside the windows instead of over them
dock on|off|show         the NieR dock instead of COSMIC's
panel on|off             COSMIC's top panel
notify on|off            NieR cards for notifications instead of COSMIC's
clip [on|off]            open the clipboard history; keep one or not
lock on|off              the NieR lock screen instead of COSMIC's
lang <code>|system       en ru ja ko zh-Hans zh-Hant es fr it de, or the system's language
pin on [monitor] | off   always on screen beside the windows, cannot be closed
```

## Lock screen

![The lock screen](docs/screenshots/lock.png)

`nier-menu lock on`, or **Logout → Lock Unit** in the menu, and it comes up whenever COSMIC's would: with
<kbd>Super</kbd>+<kbd>Esc</kbd>, after a while without use, before the computer sleeps. PAM checks the password, as with COSMIC's.

- <kbd>F8</kbd> changes to COSMIC's lock screen until the next lock. That one also takes over by itself if this one breaks or does not
  come up within 4 seconds. The compositor keeps the screen closed meanwhile.
- It is for your user only. COSMIC's session starts its lock screen by its name; `lock on` puts a file of that name into
  `~/.local/bin`, `lock off` takes it away. That folder has to come first in the `PATH` of the session, as on Pop!_OS.
- Should it ever not let you in: <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F3</kbd>, log in there, `sudo loginctl unlock-sessions`.
- The on-screen keyboard is only in COSMIC's: press <kbd>F8</kbd>.

## Login screen

![The login screen](docs/screenshots/login.png)

It takes the place of `cosmic-greeter` when the computer starts. It is for the whole computer and not only for you, so it is
installed on its own and needs your password:

```sh
login/try.sh                # shows it in a window; the password there is "nier", nobody is logged in
sudo login/install.sh       # after ./install.sh; appears after the next restart
```

<kbd>↑</kbd> <kbd>↓</kbd> pick the user, <kbd>F2</kbd> the session, <kbd>F8</kbd> brings up COSMIC's own login screen. That one also
comes up by itself if this one breaks or does not appear within 15 seconds. Users, sessions, the check of the password (greetd and
PAM) and the user's keyboard layouts are the same as with COSMIC's.

- After an update of this project run `sudo login/install.sh` again.
- The on-screen keyboard, the screen reader and the magnifier are only in COSMIC's own: press <kbd>F8</kbd>.
- No file of COSMIC is changed. `sudo /usr/local/lib/nier-login/remove.sh` takes it off again; `./uninstall.sh` does not.
- If something goes wrong: <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F3</kbd> opens a text login, where the same command works.

## Uninstall

```sh
./uninstall.sh
```

This gives COSMIC its dock, top panel, notifications, lock screen, launcher and shortcuts back, and the look it had if you want. Your tasks and settings stay in
`~/.local/share/nier-cosmic/data`.

## Good to know

- Nothing is sent anywhere. The update page asks Flatpak and Snap for updates, as those programs do themselves.
- The update page only looks. Its buttons open a terminal, where `apt` and `flatpak` ask before they change anything.
  Among system packages only `apt` is supported.
- Only maximized windows fill the frame; COSMIC does not let other programs place windows freely.
- That maximized windows follow the frame relies on how COSMIC 1.12 behaves. A COSMIC update may change it.
- `nier-menu panel off` takes COSMIC's top panel away, also from Configuration, Panel & Dock. With it goes every
  applet, also those that a shortcut opens. The tray moves into the menu, to Console, Background Apps: a click opens the
  program, the arrow or a right click its menu. The first time this takes up to two minutes, until COSMIC's own tray service
  has ended. The installer does not offer it.
- With the NieR notifications COSMIC's panel restarts once when they are turned on or off and at every login: COSMIC's own
  service has to let go of them first. The bell in the panel stays empty meanwhile. The list is kept in memory only and is
  gone after a restart of the menu. "Do not disturb" is the same switch as COSMIC's. If the menu does not run, nobody shows
  notifications; `nier-menu notify off` hands them back.
- The clipboard history is in memory only and gone after a restart of the menu. What a password manager marks as secret stays
  out of it; not every program marks it. A shortcut that had Super+V comes back with `nier-menu clip off`.
- The Quickshell bundle is not updated by your system, but by running `./install.sh` of a newer version.
- The theme, the menu and the dock are always light, also when COSMIC is switched to dark: the game has no other menu. Dark mode
  then only tells other programs, browsers for example, to be dark.
- The translations were made by a language model, not by native speakers. Corrections are welcome, see
  [menu/i18n](menu/i18n/README.md). `install.sh` and the terminal command speak English only.

## How it works

The interface is QML on Quickshell. `menu/scripts/windows.py` lists and controls windows by speaking COSMIC's Wayland
protocols directly, in plain Python; `menu/scripts/notify.py` does the same with D-Bus for the notifications. For the frame, the menu reserves the edges of the monitor as a panel would. What the
look is based on is written down in [docs/references.md](docs/references.md).

## Credits and licence

MIT, see [LICENSE](LICENSE) and [NOTICE](NOTICE). Tabs, menu, search and information panel are derived from
[NierProjectLinux](https://github.com/minthiex/NierProjectLinux) by minthiex (MIT), a shell for Hyprland.

A fan project, not affiliated with or endorsed by Square Enix, PlatinumGames or System76. *NieR: Automata* is a trademark of
Square Enix. No pictures, sounds or fonts from the game are included; the wallpaper and the backgrounds are drawn by
`theme/make_wallpaper.py`.
