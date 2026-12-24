pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The desktop's notifications, from scripts/notify.py (it runs while Registry.notify is on): the cards on screen and
// the list in the menu. They live in memory only.
QtObject {
    id: root
    property var list: []                 // newest first: [{ id, app, entry, title, body, image, actions, urgency, time, ... }]
    property var missed: []               // ids whose card went away by itself and that the menu has not shown yet
    property ListModel cards: ListModel {}          // { nid, going }: newest first
    readonly property int most: 4         // cards at once
    property string output: ""            // the monitor the cards are on
    property bool quiet: false            // do not disturb: no cards, only the list. The switch is the one of COSMIC
    property string other: ""             // another program that has the notifications and keeps them

    function get(id) { for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i]; return null }
    function appName(n) {
        var e = n.entry !== "" ? entryOf(n.entry) : null
        return e && e.name ? e.name : n.app !== "" && n.app !== "notify-send" ? n.app : Tr.t("Notification")
    }
    function entryOf(id) { return DockModel.entryOf(id) || DockModel.entryOf(id.replace(/\.desktop$/, "")) }
    // the picture of a card: what the program sent, else its icon
    function source(n) {
        if (n.image.charAt(0) === "/") return "file://" + n.image.split("/").map(encodeURIComponent).join("/")
        var own = n.image !== "" ? Quickshell.iconPath(n.image, true) : ""
        if (own !== "") return own
        var e = n.entry !== "" ? entryOf(n.entry) : n.app !== "" ? DockModel.entryOf(n.app) : null
        return e && e.icon ? Quickshell.iconPath(e.icon, true) : ""
    }
    // how long a card stays, in ms; 0: until it is clicked
    function stay(n) {
        if (n.timeout > 0) return Math.max(2500, n.timeout)
        return n.timeout === 0 || n.urgency >= 2 ? 0 : n.urgency === 0 ? 4000 : 6000
    }

    // ---- what the user does ----
    function send(o) { if (proc.running) proc.write(JSON.stringify(o) + "\n") }
    function drop(id) { list = list.filter(n => n.id !== id); missed = missed.filter(x => x !== id); hide(id) }
    function dismiss(id) { send({ do: "close", id: id, why: 2 }); drop(id) }
    function clear() { list.map(n => n.id).forEach(dismiss) }
    function setQuiet(on) { send({ do: "quiet", on: on }) }
    function seen() { if (missed.length > 0) missed = [] }
    // a button, or "" for a click on the card itself: what the program offers for that, and its window comes forward
    function act(id, key) {
        var n = get(id)
        if (!n) return
        var open = key === ""
        if (open && n.actions.some(a => a[0] === "default")) key = "default"
        if (key !== "") send({ do: "action", id: id, key: key }); else send({ do: "close", id: id, why: 2 })
        if (open || key === "default") { raise.n = n; raise.restart() }
        if (n.resident && key !== "") hide(id); else drop(id)
    }
    // Programs cannot raise themselves without a token that only the clicked surface could give them. So the menu does
    // it, a moment later, unless the program has just brought a window up.
    property var raise: Timer {
        property var n: null
        interval: 250
        onTriggered: {
            var e = n.entry !== "" ? root.entryOf(n.entry) : null
            var mine = Windows.list.filter(w => e ? DockModel.keyOf(w.app) === e.id : n.app !== "" && Windows.appName(w.app).toLowerCase() === n.app.toLowerCase())
            if (mine.length > 0 && !mine.some(w => w.activated)) Windows.send("activate", mine.reduce((x, y) => y.used > x.used ? y : x).id)
        }
    }

    // ---- cards ----
    function at(id) { for (var i = 0; i < cards.count; i++) if (cards.get(i).nid === id) return i; return -1 }
    function hide(id) { var i = at(id); if (i >= 0) cards.setProperty(i, "going", true) }       // the card leaves, then calls gone
    function gone(id) { var i = at(id); if (i >= 0 && cards.get(i).going) cards.remove(i) }
    function expire(id) {
        var n = get(id)
        hide(id)
        if (n && n.transient) { send({ do: "close", id: id, why: 1 }); drop(id) }
        else if (n && missed.indexOf(id) < 0) missed = missed.concat([id])
    }
    function add(n) {
        n.time = Qt.formatTime(new Date(), "HH:mm")
        var i = at(n.id), had = get(n.id) !== null
        list = had ? list.map(x => x.id === n.id ? n : x) : [n].concat(list)
        missed = missed.filter(x => x !== n.id)
        if (quiet) { if (n.transient) { send({ do: "close", id: n.id, why: 1 }); drop(n.id) } else missed = missed.concat([n.id]); return }
        if (i >= 0 && !cards.get(i).going) return               // changed in place
        if (i >= 0) cards.remove(i)
        if (cards.count === 0) output = Session.lastOutput()
        cards.insert(0, { nid: n.id, going: false })
        // too many: the oldest goes, those that matter last
        var up = []
        for (var k = cards.count - 1; k > 0; k--) if (!cards.get(k).going) up.push(cards.get(k).nid)
        if (up.length >= most) expire(up.find(x => { var o = get(x); return !o || o.urgency < 2 }) || up[0])
    }

    function accept(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.quiet !== undefined) { quiet = d.quiet; if (quiet) for (var i = cards.count - 1; i >= 0; i--) if (!cards.get(i).going) expire(cards.get(i).nid) }
        else if (d.add) add(d.add)
        else if (d.gone !== undefined) drop(d.gone)
        else if (d.own !== undefined) other = d.own ? "" : d.who
    }
    property var proc: Process {
        running: Registry.notify
        command: ["sh", Quickshell.shellPath("scripts/host.sh"), "python3", "-I", Quickshell.shellPath("scripts/notify.py"), "serve"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.accept(line) }
        onExited: { root.list = []; root.missed = []; root.cards.clear(); root.other = ""; if (Registry.notify) again.start() }
    }
    property var again: Timer { interval: 1500; onTriggered: if (Registry.notify) root.proc.running = true }
    property var opened: Connections {     // COSMIC's own switch may have been used meanwhile
        target: Session
        function onShownChanged() { if (Session.shown) root.send({ do: "look" }) }
    }
}
