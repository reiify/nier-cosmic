# Changelog

## 0.6.0 - 2026-12-24

- A lock screen in the same style, in place of COSMIC's: `nier-menu lock on`, or Logout, Lock Unit. Off by default. It comes up at
  the same moments as COSMIC's, also before the computer sleeps; if it fails, COSMIC's takes the lock over without opening it
- A new Quickshell bundle, built with the session lock. `./install.sh` fetches it
- French, as the tenth language

## 0.5.0 - 2026-12-24

- A login screen in the same style, in place of COSMIC's: `sudo login/install.sh`, on its own because it is for the whole
  computer. Users, session, keyboard layout, restart and shut down; COSMIC's own login screen comes up with F8 and whenever this
  one fails. `login/try.sh` shows it in a window first

## 0.4.0 - 2026-12-24

- Status line in the menu, beside the clock: keyboard layout (a click switches it), network, volume (the wheel changes it),
  battery, and in red when a program uses the microphone or a camera
- The dock shows time, keyboard layout, date and battery instead of "Select an application"
- The tray in the menu while COSMIC's top panel is away: Console, Background Apps, with the programs' own menus; their number is
  in the status line
- A clipboard history, opened with Super+V: Archive, Clipboard. In memory only, off by default (`nier-menu clip on`); what a
  password manager marks as secret stays out of it
- With the menu beside the windows the dock comes out at the bottom edge too
- The page Microphone names the programs that use the microphone or a camera
- Fixed: with COSMIC's own dock the menu beside the windows stood too low and partly under the dock; it now takes exactly what
  panel and dock leave free
- Fixed: the list kept its first entry marked when the open page was another one

## 0.3.1 - 2026-12-24

- The theme also covers COSMIC's dark mode, with the same colours; the dark look you had is saved with the rest
- Fixed: on COSMIC 1.12 the wallpaper of the theme did not appear unless Fresco was running
- To get both, run `./install.sh --menu --theme` again

## 0.3.0 - 2026-12-24

- Notifications as cards in the style of the game's message windows, instead of COSMIC's: `nier-menu notify on`, or the entry
  Notifications under Communication, which also lists the missed ones. Off by default
- `nier-menu panel off` takes COSMIC's top panel away, also from Configuration, Panel & Dock

## 0.2.0 - 2026-12-24

- The menu and the dock speak Russian, Japanese, Korean, Chinese (simplified and traditional), Spanish, Italian and German:
  the system's language, or one picked in Configuration, Menu Language
- The search finds entries by their translated and their English names
- The calendar uses the month names and the first day of the week of the language

## 0.1.0 - 2026-12-24

First version, made and tested on Pop!_OS 24.04 with COSMIC 1.12.

- Menu with tabs, information panels, search, calculator and a list of open windows
- Shown over everything or beside the windows, on one monitor or on all
- Fits monitors from 1280 x 720 after scaling, also with fractional scales
- Dock in the style of the game's help line, instead of COSMIC's
- Theme for COSMIC: colours, fonts, terminal colours, wallpaper; the previous look is saved and can be restored
- Installer and uninstaller for the current user, without a password
- An own Quickshell bundle (26 MB) for systems that have none, built in a container by `packaging/build.sh`
