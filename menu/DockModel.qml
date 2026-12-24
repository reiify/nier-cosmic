pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What the dock shows: the kept apps (the first time those of the COSMIC dock), then other apps with open windows.
QtObject {
    id: root
    // { key, entry, name, kept } ; changes only when an app is added, removed or moved
    property var items: []
    readonly property var kept: Registry.dockApps.length > 0 ? Registry.dockApps : imported
    property var imported: []
    property var cosmic: FileView {
        path: Quickshell.env("HOME") + "/.config/cosmic/com.system76.CosmicAppList/v1/favorites"
        blockLoading: true
        printErrors: false
        Component.onCompleted: {
            var ids = (text().match(/"([^"]+)"/g) || []).map(s => s.slice(1, -1))
            root.imported = ids.length > 0 ? ids : ["com.system76.CosmicFiles", "com.system76.CosmicTerm", "com.system76.CosmicSettings"]
        }
    }

    function entryOf(id) { return DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id) }
    function keyOf(id) { var e = entryOf(id); return e ? e.id : id }
    function windowsOf(key) { return Windows.list.filter(w => root.keyOf(w.app) === key) }

    function rebuild() {
        var out = [], seen = {}
        var add = (id, isKept) => {
            var e = entryOf(id), k = e ? e.id : id
            if (seen[k] || (isKept && !e)) return             // a kept app that is not installed is left out
            seen[k] = true
            out.push({ key: k, entry: e, name: e ? e.name : Windows.appName(id), kept: isKept })
        }
        kept.forEach(id => add(id, true))
        Windows.list.forEach(w => { if (w.app !== "") add(w.app, false) })
        var sig = x => x.map(i => i.key + i.kept).join("|")
        if (sig(out) !== sig(items)) items = out
    }
    onKeptChanged: rebuild()
    property var follow: Connections {
        target: Windows
        function onEntriesChanged() { root.rebuild() }
    }
    property var installed: Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { Qt.callLater(root.rebuild) }
    }

    // Programs cannot raise themselves without a token that only the clicked surface could give them. So the menu brings the
    // window forward, a moment later, unless the program has just done it. names: ids or names it may be known by
    function raise(names) { later.names = names.filter(n => n !== ""); later.restart() }
    property var later: Timer {
        property var names: []
        interval: 250
        onTriggered: {
            var ids = names.map(n => root.entryOf(n) || root.entryOf(n.replace(/\.desktop$/, ""))).filter(e => e).map(e => e.id), low = names.map(n => n.toLowerCase())
            var mine = Windows.list.filter(w => ids.indexOf(root.keyOf(w.app)) >= 0 || low.indexOf(Windows.appName(w.app).toLowerCase()) >= 0)
            if (mine.length > 0 && !mine.some(w => w.activated)) Windows.send("activate", mine.reduce((x, y) => y.used > x.used ? y : x).id)
        }
    }

    function store(list) { Registry.dockApps = list; Registry.save() }
    function keep(key, on) { var l = kept.map(keyOf).filter(k => k !== key); store(on ? l.concat([key]) : l) }
    function move(key, d) {
        var l = kept.map(keyOf), i = l.indexOf(key), j = i + d
        if (i < 0 || j < 0 || j >= l.length) return
        l.splice(j, 0, l.splice(i, 1)[0])
        store(l)
    }

    property string output: ""           // the monitor whose dock is used
    signal started()                      // beside the menu the new window goes into the frame there
    function start(item) {
        if (!item.entry) return
        started()
        var c = item.entry.command
        Quickshell.execDetached({ command: Panes.host(item.entry.runInTerminal ? ["cosmic-term", "--"].concat(c) : c),
                                  workingDirectory: item.entry.workingDirectory || Panes.home })
    }
    // a click: start it, bring its window forward, go through several, or put the active one away
    function click(item) {
        var w = windowsOf(item.key)
        if (w.length === 0) { start(item); return }
        var a = w.findIndex(x => x.activated)
        if (w.length === 1) { Windows.send(a === 0 ? "minimize" : "activate", w[0].id); return }
        var next = a >= 0 ? w[(a + 1) % w.length] : w.reduce((x, y) => y.used > x.used ? y : x)
        Windows.send("activate", next.id)
    }
}
