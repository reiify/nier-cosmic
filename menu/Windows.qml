pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The open windows, from scripts/windows.py (it runs only while the menu is on screen).
QtObject {
    id: root
    property bool active: false
    property var list: []                 // [{ id, app, title, output, geo, here, used, maximized, minimized, activated, ... }]
    // the same windows, but changed only when one opens or closes: menus built from it do not flicker with every title
    property var entries: []              // [{ id, name }]
    property string lastActive: ""        // COSMIC marks no window as active while the menu has the keyboard
    property int layout: -1               // the keyboard layout in use, counted from 0
    signal opened(string id)

    readonly property var names: ({ "com.anthropic.Claude": "Claude" })
    function appName(app) {
        var e = DesktopEntries.heuristicLookup(app)
        if (e && e.name) return e.name
        var c = names[app] || String(app).replace(/^.*\./, "").replace(/[-_]/g, " ")
        return c === "" ? "Window" : c.charAt(0).toUpperCase() + c.substring(1)
    }
    function get(id) { for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i]; return null }
    function nameOf(id) { for (var i = 0; i < entries.length; i++) if (entries[i].id === id) return entries[i].name; return "" }
    function byName(name) { for (var i = 0; i < entries.length; i++) if (entries[i].name === name) return get(entries[i].id); return null }
    function stateOf(w) {
        var s = []
        if (w.activated) s.push("active")
        if (w.minimized) s.push("minimized")
        else if (w.fullscreen) s.push("full screen")
        else if (w.maximized) s.push("maximized")
        if (!w.here) s.push("other workspace")
        return s.length > 0 ? s.join(", ") : "open"
    }

    function send(cmd, id, extra) { if (proc.running) proc.write(cmd + " " + id + (extra ? " " + extra : "") + "\n") }

    function accept(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.layout !== undefined) { layout = d.layout; return }
        var before = {}, first = !root.ready
        list.forEach(w => { if (w.output !== "") before[w.id] = true })
        list = d.windows
        var now = list.find(w => w.activated)
        if (now) lastActive = now.id
        var used = {}, out = d.windows.map(w => {
            var old = nameOf(w.id), n = old
            if (n === "" || used[n]) { var base = appName(w.app), i = 2; n = base; while (used[n] || (n !== old && d.windows.some(x => x.id !== w.id && nameOf(x.id) === n))) n = base + " (" + (i++) + ")" }
            used[n] = true
            return { id: w.id, name: n }
        })
        if (JSON.stringify(out) !== JSON.stringify(entries)) entries = out
        ready = true
        if (!first) d.windows.forEach(w => { if (!before[w.id] && w.output !== "") opened(w.id) })     // once it is known where it is
    }
    property bool ready: false
    onActiveChanged: if (!active) ready = false

    property var proc: Process {
        running: root.active
        command: Panes.host(["python3", "-I", Panes.script("windows.py"), "watch"])
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.accept(line) }
        onExited: if (root.active) again.start()
    }
    property var again: Timer { interval: 1500; onTriggered: if (root.active) root.proc.running = true }
}
