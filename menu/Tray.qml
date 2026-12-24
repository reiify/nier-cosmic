pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The programs that sit in the tray, from scripts/tray.py. It runs while COSMIC's panel is away; with the panel they are there.
// The page Console, Background Apps shows them as buttons, and in their place the menu of one of them.
QtObject {
    id: root
    readonly property string page: "Console/Background Apps"
    property var items: []                // [{ id, title, name, menu }] ; changes only when one comes, goes or gets a new name
    property var icons: ({})              // id -> what to load
    property int count: 0                 // those that have something to show
    property bool alert: false            // one of them wants attention
    property string other: ""             // another program that has the tray
    property bool held: false             // COSMIC's panel is about to come back (nier-menu panel on)
    signal left()                         // a program was called: the menu makes way

    // ---- the menu of one program ----
    property int open: 0                  // its id
    property var trail: [0]               // the submenus on the way, 0 is the top
    property var entries: []
    readonly property var current: items.find(i => i.id === open) || null

    readonly property var rows: other !== "" ? [["SHOWN BY", other, -1, ""]] : items.length === 0 ? [["NO BACKGROUND APPS", "", -1, ""]] : []
    readonly property var actions: current === null
        ? items.map(i => ({ label: i.title, raw: true, tray: i.id, call: () => activate(i.id), more: i.menu ? () => show(i.id) : undefined }))
        : [{ label: "\u2039 " + current.title, raw: true, tray: current.id, call: () => back() }]
            .concat(entries.map(e => ({ label: (e.mark === true ? "\u2713 " : "") + e.label, raw: true, off: !e.on, call: () => choose(e), more: e.more ? () => choose(e) : undefined })))

    function send(o) { if (proc.running) proc.write(JSON.stringify(o) + "\n") }
    function activate(id) { send({ do: "activate", id: id }) }
    function show(id) { open = id; trail = [0]; entries = []; send({ do: "menu", id: id, parent: 0 }) }
    function choose(e) {
        if (!e.on) return
        if (e.more) { trail = trail.concat([e.id]); send({ do: "menu", id: open, parent: e.id }) }
        else { send({ do: "click", id: open, entry: e.id }) }
    }
    function back() {
        if (trail.length < 2) { open = 0; entries = []; return }
        trail = trail.slice(0, -1)
        send({ do: "menu", id: open, parent: trail[trail.length - 1] })
    }
    function close() { open = 0; trail = [0]; entries = [] }

    function source(id) {
        var i = icons[id] || ""
        if (i.charAt(0) === "/") return "file://" + i.split("/").map(encodeURIComponent).join("/")
        var own = i !== "" ? Quickshell.iconPath(i, true) : ""
        if (own !== "") return own
        var item = items.find(x => x.id === id), e = item ? DockModel.entryOf(item.name) || DockModel.entryOf(item.title) : null
        return e && e.icon ? Quickshell.iconPath(e.icon, true) : ""
    }

    function accept(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.items) {
            var pics = {}, bare = d.items.map(i => { pics[i.id] = i.icon; return { id: i.id, title: i.title, name: i.name, menu: i.menu } })
            icons = pics
            if (JSON.stringify(bare) !== JSON.stringify(items)) items = bare
            count = d.items.filter(i => i.status !== "Passive").length
            alert = d.items.some(i => i.status === "NeedsAttention")
            if (open !== 0 && !d.items.some(i => i.id === open)) close()
        } else if (d.menu !== undefined) { if (d.menu === open && d.parent === trail[trail.length - 1]) entries = d.entries }
        else if (d.plain !== undefined) show(d.plain)
        else if (d.done !== undefined) {
            var it = items.find(i => i.id === d.done)
            if (it) DockModel.raise([it.name, it.title])
            close(); left()
        } else if (d.own !== undefined) other = d.own ? "" : d.who
    }
    readonly property bool wanted: !Registry.panel && !held
    property var proc: Process {
        running: root.wanted
        command: ["sh", Quickshell.shellPath("scripts/host.sh"), "python3", "-I", Quickshell.shellPath("scripts/tray.py"), "serve"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.accept(line) }
        onExited: { root.close(); root.items = []; root.icons = ({}); root.count = 0; root.alert = false; root.other = ""; if (root.wanted) again.start() }
    }
    property var again: Timer { interval: 1500; onTriggered: root.proc.running = Qt.binding(() => root.wanted) }
    // the panel did not come after all, or went again
    property var release: Timer { interval: 5000; running: root.held; onTriggered: root.held = false }
}
