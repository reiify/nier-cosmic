pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Which sub-functions are hidden and in what order the others are shown (Arrange), kept in data/menu.json.
QtObject {
    id: root

    readonly property string file: Quickshell.env("HOME") + "/.local/share/nier-cosmic/data/menu.json"
    property var hidden: []               // ["Menu/Sub"] sub-functions taken out of their menu
    property var removed: []              // ["Menu/Sub"] built-in sub-functions removed for good (not even restorable)
    property var order: ({})              // menu -> [sub names] in the user's order
    property bool side: false             // the menu stays and the windows fill the frame on its right
    property string screen: ""           // ... on this monitor
    property bool pinned: false           // always on screen, cannot be closed (nier-menu pin on|off); implies side
    property string lang: ""             // language of the menu, "" = the system's (nier-menu lang)
    property bool all: false              // a menu on every monitor instead of one
    property bool dock: false             // the dock at the bottom of every monitor (nier-menu dock on|off)
    property bool notify: false           // NieR cards for notifications instead of COSMIC's (nier-menu notify on|off)
    property bool clip: false             // a history of what was copied (nier-menu clip on|off)
    property var dockApps: []             // desktop entry ids kept in the dock

    // COSMIC's own top panel (nier-menu panel on|off). Its list is the truth: the panel can also be switched in COSMIC's settings
    property bool panel: true
    property var panels: FileView {
        path: Quickshell.env("HOME") + "/.config/cosmic/com.system76.CosmicPanel/v1/entries"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.panel = text().indexOf("\"Panel\"") >= 0
    }

    // the lock screen (nier-menu lock on|off): ours is in use while its starter lies before COSMIC's
    property bool lock: false
    property var starter: FileView {
        path: Quickshell.env("HOME") + "/.local/bin/cosmic-greeter"
        blockLoading: true
        printErrors: false
        onLoaded: root.lock = text().indexOf("nier-cosmic") >= 0
    }

    // the file is watched: an edit made outside the shell is picked up (instead of being overwritten by the
    // next save from memory)
    property var store: FileView {
        path: root.file
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parse()
    }

    Component.onCompleted: parse()

    // a file that is half written or broken keeps what is already loaded
    property string lastText: ""
    property var ownTexts: []             // our own writes not yet seen back by the watcher (oldest first)
    function parse() {
        var t = store.text()
        // the watcher reporting one of our own writes (maybe an older one, when several saves were quick): not an edit
        var k = ownTexts.indexOf(t)
        if (k >= 0) { ownTexts = ownTexts.slice(k + 1); return }
        if (t === lastText) return
        try {
            var d = JSON.parse(t)
            lastText = t
            hidden = d.hidden || []
            removed = d.removed || []
            order = d.order || ({})
            side = d.side === true
            screen = d.screen || ""
            pinned = d.pinned === true
            all = d.all === true
            lang = d.lang || ""
            dock = d.dock === true
            notify = d.notify === true
            clip = d.clip === true
            dockApps = d.dockApps || []
        } catch (e) {}
    }

    // written through the FileView itself: atomic, and in order (separate writer processes could finish out of order
    // and an older state would win). lastText makes the watcher ignore our own write.
    function save() {
        lastText = JSON.stringify({ hidden: hidden, removed: removed, order: order, side: side, screen: screen, pinned: pinned, lang: lang, all: all, dock: dock, notify: notify, clip: clip, dockApps: dockApps })
        ownTexts = ownTexts.concat([lastText]).slice(-32)
        store.waitForJob()                  // a write still in progress would swallow this one (tested: quick ▲/▼ clicks)
        store.setText(lastText)
    }

    function isHidden(key) { return hidden.indexOf(key) >= 0 }
    function hide(key) { if (!isHidden(key)) { hidden = hidden.concat([key]); save() } }
    function restore(key) { hidden = hidden.filter(k => k !== key); save() }
    function isRemoved(key) { return removed.indexOf(key) >= 0 }
    // remove a hidden sub-function for good (delete its entry in menu.json "removed" to get it back)
    function removeSub(key) {
        var tab = key.split("/")[0], sub = key.substring(key.indexOf("/") + 1)
        var page = Pages.list.filter(p => p.label === tab)[0]
        var builtin = page !== undefined && page.subs.some(s => s.name === sub)
        hidden = hidden.filter(k => k !== key)
        if (builtin && !isRemoved(key)) removed = removed.concat([key])
        if (order[tab]) {
            var o = Object.assign({}, order)
            o[tab] = o[tab].filter(n => n !== sub)
            order = o
        }
        save()
    }

    // what the "Restore Functions" sub-function shows: one button per hidden sub-function (click: bring it back,
    // its "\u2212": remove it for good)
    readonly property string restoreName: "Restore Functions"
    function restoreSpec() {
        var keys = hidden.filter(k => !isRemoved(k))
        return {
            rows: [["HIDDEN", keys.length === 0 ? "every entry is shown" : keys.length + (keys.length === 1 ? " entry" : " entries")]],
            actions: keys.map(k => ({ label: Tr.t(k.substring(k.indexOf("/") + 1)) + "  \u00b7  " + Tr.tab(k.split("/")[0]), raw: true, restoreKey: k, removeKey: k }))
        }
    }

    // the visible sub-functions of a menu, in the user's order (new ones go last)
    function arrange(tab, subs) {
        var vis = subs.filter(s => !isHidden(tab + "/" + s.name) && !isRemoved(tab + "/" + s.name))
        var o = order[tab] || []
        return vis.map((s, i) => ({ s: s, r: o.indexOf(s.name) >= 0 ? o.indexOf(s.name) : o.length + i }))
                  .sort((a, b) => a.r - b.r).map(x => x.s)
    }
    function hiddenSubs(tab, subs) { return subs.filter(s => isHidden(tab + "/" + s.name) && !isRemoved(tab + "/" + s.name)) }
    // move a sub-function up (-1) or down (+1) among the visible ones
    function move(tab, subs, name, delta) {
        var names = arrange(tab, subs).map(s => s.name)
        var i = names.indexOf(name), j = i + delta
        if (i < 0 || j < 0 || j >= names.length) return
        names.splice(j, 0, names.splice(i, 1)[0])
        var o = Object.assign({}, order)
        o[tab] = names
        order = o
        save()
    }
}
