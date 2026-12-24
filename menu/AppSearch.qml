import Quickshell
import QtQuick

// What the search box finds: installed applications, sub-functions and menus.
//   search(q) -> up to 10 results [{ name, key, loc, kind, rank, entry? }]   kind: "app" | "function" | "menu"
QtObject {
    id: finder
    required property var pages

    // compared without punctuation, in any script ("wifi" finds "Wi-Fi", Russian names work too)
    function norm(s) { return String(s || "").toLowerCase().replace(/ё/g, "е").replace(/[-_.,:;!?'"()\[\]{}\/\\|&+*#@~`]+/g, "").replace(/ +/g, " ") }
    function rank(name, nq) {
        var n = norm(name)
        return n.indexOf(nq) === 0 ? 0 : n.indexOf(" " + nq) >= 0 ? 1 : n.indexOf(nq) >= 0 ? 2 : -1
    }
    function search(q) {
        var nq = norm(q).trim()
        if (nq === "") return []
        var found = [], list = DesktopEntries.applications.values
        for (var k = 0; k < list.length; k++) {
            var e = list[k]
            if (e.noDisplay) continue
            var r = rank(e.name, nq)
            if (r < 0 && nq.length >= 3 && (rank(e.genericName, nq) >= 0 || e.keywords.some(w => rank(w, nq) === 0))) r = 3
            if (r >= 0) found.push({ name: e.name, key: "", loc: "", kind: "app", rank: r, entry: e })
        }
        for (var t = 0; t < pages.length; t++) {
            var pg = pages[t]
            if (pg.subs.length === 0) continue
            var rt = rank(pg.label, nq)
            if (rt >= 0) found.push({ name: pg.label, key: pg.label + "/" + pg.subs[0].name, loc: "menu", kind: "menu", rank: rt })
            for (var u = 0; u < pg.subs.length; u++) {
                var sb = pg.subs[u], rs = rank(sb.name, nq)
                if (rs < 0 && nq.length >= 3 && rank(sb.desc, nq) >= 0) rs = 4
                if (rs >= 0) found.push({ name: sb.name, key: pg.label + "/" + sb.name, loc: pg.label, kind: "function", rank: rs })
            }
        }
        var order = { app: 0, function: 1, menu: 2 }
        found.sort((a, b) => a.rank - b.rank || order[a.kind] - order[b.kind] || a.name.localeCompare(b.name))
        return found.slice(0, 10)
    }
}
