pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What a sub-function shows, keyed "<Tab>/<Name>".
//  script / args : scripts/<script> <args...> prints  key <TAB> value [<TAB> percent [<TAB> click command]]
//  interval      : refresh every N ms (0 = only when opened)
//  rows          : static [key, value] rows          calendar : show the month
//  input         : { placeholder, cmd }   Enter runs cmd + [text]
//  notices       : show the list of notifications
//  actions       : { label, cmd, term?, quiet?, confirm? } | { label, page } (COSMIC Settings page) | { label, entry } (app)
//                  | { label, call, more?, cut?, off?, tray?, thumb? } (functions of the menu: a click, its arrow, its "-"; off: only
//                    to read; tray: id of the program whose icon it shows; thumb: a picture's file)
QtObject {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string base: home + "/.local/share/nier-cosmic"

    // which of the programs the menu can use are here: a button or an entry that needs a missing one is left out
    property var have: ({})
    property var look: Process {
        running: true
        command: root.host(["sh", "-c", "for c; do command -v \"$c\" >/dev/null && echo \"$c\"; done", "sh", "apt-get", "flatpak", "snap", "fresco",
                            "claude", "playerctl", "system76-power", "powerprofilesctl", "system-config-printer", "nmcli", "bluetoothctl"])
        stdout: StdioCollector { onStreamFinished: { var h = {}; text.split("\n").forEach(l => { if (l !== "") h[l] = true }); root.have = h } }
    }
    function need(bin, actions) { return have[bin] ? actions : [] }

    function script(name) { return Quickshell.shellPath("scripts/" + name) }
    // every program starts with the desktop's own environment, not with what nier-menu sets for the menu
    function host(cmd) { return ["sh", script("host.sh")].concat(cmd) }
    function info(topic, interval, extra) { return Object.assign({ script: "info.sh", args: [topic], interval: interval }, extra || {}) }
    function dir(path) { return { script: "info.sh", args: ["dir", path], interval: 8000, actions: [{ label: "Open Folder", cmd: ["sh", script("open-dir.sh"), path] }] } }
    function page(label, name) { return { label: label, page: name } }
    function quiet(label, cmd) { return { label: label, cmd: cmd, quiet: true } }
    // a command line in a terminal that stays open until Enter, so its result can be read
    function hold(label, line, confirm) { return { label: label, term: true, confirm: confirm === true,
        cmd: ["sh", "-c", line + "; printf '\\n[%s] press Enter to close' \"$?\"; read -r _"] } }
    function sure(label, cmd, isQuiet) { return { label: label, cmd: cmd, confirm: true, quiet: isQuiet === true } }

    // installed apps of the given desktop categories, by name
    function appsOf(cats, not) {
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && cats.some(c => e.categories.indexOf(c) >= 0) && !(not || []).some(c => e.categories.indexOf(c) >= 0))
            .sort((a, b) => a.name.localeCompare(b.name))
    }
    function appSpec(cats, not) {
        var list = appsOf(cats, not)
        return { rows: [["APPLICATIONS", String(list.length)]], actions: list.map(e => ({ label: e.name, entry: e })) }
    }

    readonly property var specs: ({
        "Entertainment/Music Player": info("nowplaying", 2000, { actions: need("playerctl", [
            quiet("Play / Pause", ["playerctl", "play-pause"]), quiet("Next Track", ["playerctl", "next"]),
            quiet("Previous Track", ["playerctl", "previous"])]).concat(appsOf(["Audio", "Music"]).map(e => ({ label: e.name, entry: e }))) }),
        "Entertainment/Game Library": info("gamelib", 0),
        "Entertainment/Gallery": dir("@PICTURES"),

        "Missions/Mission Board": info("todo", 0, { delay: 0,
            input: { placeholder: "New task, then Enter", cmd: ["sh", script("todo.sh"), "add"] },
            actions: [quiet("Clear Completed", ["sh", script("todo.sh"), "clear"])] }),
        "Missions/Calendar": { calendar: true },
        "Missions/Notes": info("notes", 0, { actions: [
            { label: "New Note", cmd: ["sh", "-c", "mkdir -p \"$HOME/Notes\"; f=\"$HOME/Notes/note-$(date +%Y%m%d-%H%M%S).md\"; : > \"$f\"; exec cosmic-edit \"$f\""] },
            { label: "Open Folder", cmd: ["sh", "-c", "mkdir -p \"$HOME/Notes\"; exec xdg-open \"$HOME/Notes\""] } ] }),
        "Missions/Claude": { rows: [["ASSISTANT", "Claude Code"], ["OPENS IN", "COSMIC Terminal"]],
            actions: [{ label: "Open Claude", cmd: ["claude"], term: true }] },

        "Communication/Notifications": !Registry.notify
            ? { rows: [["SHOWN BY", "COSMIC"]], actions: [{ label: "Use NieR Notifications", cmd: [Quickshell.shellPath("nier-menu"), "notify", "on"] }] }
            : { notices: true, rows: Notices.other !== "" ? [["SHOWN BY", Notices.other]] : [], actions: [
                { label: Notices.quiet ? "Show New Ones Again" : "Do Not Disturb", call: () => Notices.setQuiet(!Notices.quiet) },
                { label: "Clear All", call: () => Notices.clear() },
                { label: "Use COSMIC Notifications", cmd: [Quickshell.shellPath("nier-menu"), "notify", "off"] }] },

        "Console/Terminal": { rows: [["EMULATOR", "COSMIC Terminal"], ["SHELL", String(Quickshell.env("SHELL")).replace(/^.*\//, "")]],
            actions: [{ label: "Open Terminal", cmd: ["cosmic-term"] }, { label: "Open Root Terminal", cmd: ["sudo", "-i"], term: true }] },
        "Console/System Monitor": { script: "monitor.sh", interval: 2000, actions: [{ label: "Open System Monitor", cmd: ["cosmic-monitor"] }] },
        "Console/Process Manager": { script: "processes.sh", interval: 3000 },
        // the rows and buttons come from Tray while COSMIC's panel is away
        "Console/Background Apps": { rows: [["SHOWN BY", "COSMIC"]] },
        // rows: shown until the script answers. Everything that changes the system runs in a terminal, where apt and
        // Flatpak list what they will do and ask; snap does not ask, so its button does
        "Console/Update Manager": { script: "updates.sh", interval: 0, rows: [["CHECKING", "apt, Flatpak, Snap ..."]], actions: need("apt-get", [
            hold("Refresh Package Lists", "sudo apt update"),
            hold("Install System Updates", "sudo apt update && sudo apt full-upgrade")]).concat(
            need("flatpak", [hold("Update Flatpak Apps", "flatpak update")]), need("snap", [hold("Update Snap Apps", "sudo snap refresh", true)])) },
        "Console/Disk Analyzer": { script: "disks.sh", interval: 15000 },
        "Console/Hardware Information": { script: "hardware.sh", interval: 0 },

        "Archive/File Manager": info("places", 0, { actions: [{ label: "Open File Manager", cmd: ["cosmic-files"] }] }),
        "Archive/Home Directory": dir(home),
        "Archive/Documents": dir("@DOCUMENTS"),
        "Archive/Downloads": dir("@DOWNLOAD"),
        "Archive/Pictures": dir("@PICTURES"),
        "Archive/Videos": dir("@VIDEOS"),
        "Archive/Music": dir("@MUSIC"),
        "Archive/Recent Files": info("recent", 0),
        // the rows and buttons come from Clips while the history is on
        "Archive/Clipboard": { rows: [["HISTORY", "off"]], actions: [{ label: "Turn On the History", cmd: [Quickshell.shellPath("nier-menu"), "clip", "on"] }] },
        "Archive/Compressed Files": info("compressed", 0),
        "Archive/External Storage": info("external", 10000),
        "Archive/Trash": info("trash", 0, { actions: [{ label: "Open Trash", cmd: ["cosmic-files", "--trash"] }] }),

        "Network/Wi-Fi": info("wifi", 10000, { actions: [page("Wi-Fi Settings", "wireless"),
            { label: "Rescan Networks", cmd: ["nmcli", "device", "wifi", "rescan"], quiet: true, delay: 6000 }] }),
        "Network/Bluetooth": info("bluetooth", 6000, { delay: 1500, actions: [page("Bluetooth Settings", "bluetooth")] }),
        "Network/Ethernet": info("ethernet", 6000, { actions: [page("Wired Settings", "wired")] }),
        "Network/VPN": info("vpn", 8000, { actions: [page("VPN Settings", "vpn")] }),
        "Network/Network Monitor": info("netmon", 2000),
        "Network/Connection Status": info("connstatus", 6000, { actions: [page("Network Settings", "network")] }),
        "Network/IP Information": info("ip", 30000),
        "Network/DNS Settings": info("dns", 15000),
        "Network/Firewall": info("firewall", 10000),
        "Network/Nearby Devices": info("nearby", 10000),
        "Network/Data Usage": info("datausage", 6000),

        "Configuration/Appearance": info("theme", 0, { actions: [page("Appearance Settings", "appearance")] }),
        "Configuration/Wallpaper": info("wallpaper", 0, { actions: need("fresco", [{ label: "Open Fresco", cmd: ["fresco"] }]).concat(page("Wallpaper Settings", "wallpaper")) }),
        "Configuration/Color Scheme": { rows: [["PAPER", String(Theme.paper)], ["PLATE", String(Theme.paperDark)], ["INK", String(Theme.ink)],
            ["INK SOFT", String(Theme.inkSoft)], ["ACCENT", String(Theme.accent)], ["FONT", Theme.font]] },
        "Configuration/Menu Language": { rows: [["LANGUAGE", (Tr.languages.find(l => l[0] === Tr.lang) || ["", ""])[1]]],
            actions: [{ label: "System Language", cmd: [Quickshell.shellPath("nier-menu"), "lang", "system"] }].concat(Tr.languages.map(l => ({ label: l[1], raw: true, cmd: [Quickshell.shellPath("nier-menu"), "lang", l[0]] }))) },
        "Configuration/Panel & Dock": { rows: [["DOCK", Registry.dock ? "NieR dock, on every monitor" : "COSMIC dock"], ["TOP PANEL", Registry.panel ? "on" : "off"]],
            actions: [{ label: Registry.dock ? "Use the COSMIC Dock" : "Use the NieR Dock", cmd: [Quickshell.shellPath("nier-menu"), "dock", Registry.dock ? "off" : "on"] },
                { label: Registry.panel ? "Hide the Top Panel" : "Show the Top Panel", cmd: [Quickshell.shellPath("nier-menu"), "panel", Registry.panel ? "off" : "on"] }, page("Panel Settings", "panel"), page("Panel Applets", "panel-applet"), page("Dock Settings", "dock"), page("Dock Applets", "dock-applet")] },
        "Configuration/Font Manager": info("fonts", 0, { actions: [page("Font Settings", "appearance")] }),
        "Configuration/Window Management": { rows: [["SETTINGS", "tiling, focus, window controls"]], actions: [page("Window Management Settings", "window-management")] },
        "Configuration/Workspaces": { rows: [["SETTINGS", "orientation, displays"]], actions: [page("Workspace Settings", "workspaces")] },
        "Configuration/Keybindings": info("binds", 0, { actions: [page("Keyboard Settings", "keyboard")] }),
        "Configuration/Startup Apps": info("startup", 0, { actions: [page("Startup Settings", "startup-apps")] }),
        "Configuration/Default Apps": info("defaults", 0, { actions: [page("Default Apps Settings", "default-apps")] }),

        "System/Display": info("display", 0, { actions: [page("Display Settings", "displays")] }),
        "System/Audio": info("audio", 3000, { delay: 150, actions: [
            quiet("Volume Up", ["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", "5%+"]),
            quiet("Volume Down", ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"]),
            quiet("Toggle Mute", ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]), page("Sound Settings", "sound")] }),
        "System/Microphone": info("mic", 3000, { delay: 150, actions: [
            quiet("Input Up", ["pactl", "set-source-volume", "@DEFAULT_SOURCE@", "+5%"]),
            quiet("Input Down", ["pactl", "set-source-volume", "@DEFAULT_SOURCE@", "-5%"]),
            quiet("Toggle Mute", ["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle"])] }),
        "System/Power Management": info("power", 5000, { actions: need("system76-power", [
            quiet("Battery Profile", ["system76-power", "profile", "battery"]),
            quiet("Balanced Profile", ["system76-power", "profile", "balanced"]),
            quiet("Performance Profile", ["system76-power", "profile", "performance"])]).concat(
            have["system76-power"] ? [] : need("powerprofilesctl", [
            quiet("Power Saver Profile", ["powerprofilesctl", "set", "power-saver"]),
            quiet("Balanced Profile", ["powerprofilesctl", "set", "balanced"]),
            quiet("Performance Profile", ["powerprofilesctl", "set", "performance"])]), page("Power Settings", "power")) }),
        "System/Battery Status": info("battery", 10000),
        "System/Input Devices": info("input", 0, { actions: [page("Keyboard", "keyboard"), page("Mouse", "mouse"), page("Touchpad", "touchpad")] }),
        "System/Printers": info("printers", 15000, { actions: need("system-config-printer", [{ label: "Open Printers", cmd: ["system-config-printer"] }]) }),
        "System/USB Devices": info("usb", 6000),
        "System/Language": info("language", 0, { actions: [page("Region & Language", "region-language")] }),
        "System/Date & Time": info("datetime", 5000, { actions: [page("Date & Time Settings", "date-time")] }),
        "System/Accessibility": { rows: [["SETTINGS", "magnifier, contrast, screen reader"]], actions: [page("Accessibility Settings", "accessibility")] },
        "System/Session Manager": info("session", 8000, { actions: [page("User Settings", "users")] }),
        "System/About": { script: "hardware.sh", interval: 0, actions: [page("About This Computer", "about")] },

        "Logout/Lock Unit": { rows: [["EFFECT", "locks the screen, applications keep running"], ["SHOWN BY", Registry.lock ? "NieR" : "COSMIC"]], actions: [{ label: "Lock Now", cmd: ["loginctl", "lock-session"] },
            { label: Registry.lock ? "Use the COSMIC Lock Screen" : "Use the NieR Lock Screen", quiet: true, cmd: [Quickshell.shellPath("nier-menu"), "lock", Registry.lock ? "off" : "on"] }] },
        "Logout/Logout": { rows: [["EFFECT", "COSMIC asks, then ends the session"]], actions: [sure("Log Out", ["cosmic-osd", "log-out"])] },
        "Logout/Suspend": { rows: [["EFFECT", "sleeps; wake with a key or the lid"]], actions: [sure("Suspend", ["systemctl", "suspend"])] },
        "Logout/Restart Unit": { rows: [["EFFECT", "COSMIC asks, then reboots"]], actions: [sure("Restart", ["cosmic-osd", "restart"])] },
        "Logout/Shutdown": { rows: [["EFFECT", "COSMIC asks, then powers off"]], actions: [sure("Shut Down", ["cosmic-osd", "shutdown"])] },
        "Logout/Close Interface": { rows: [["EFFECT", "quits the menu; the next start opens it again"]], actions: [{ label: "Quit Menu", quitMenu: true }] }
    })
}
