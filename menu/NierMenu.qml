import Quickshell
import Quickshell.Io
import QtQuick

// The menu screen: tabs along the top, sub-functions on the left, what the selected one shows next to them.
// Keyboard: left / right tabs, up / down sub-functions, Enter into the buttons, Esc back and close, any letter searches.
FocusScope {
    id: root
    readonly property bool shown: Session.shown
    signal quitRequested()
    property string output: ""               // name of the monitor the menu is on
    readonly property bool pinned: Registry.pinned
    readonly property bool side: Registry.side || pinned
    signal keyboardWanted()                   // the shell gives this screen the keyboard

    // ---- room: small screens (or large ones with a high scale) get a closer layout ----
    readonly property bool narrow: width < 1500
    readonly property bool low: height < 870
    readonly property int inset: narrow ? 24 : Theme.tabInset
    readonly property int tabsY: low ? 76 : Theme.menuTop
    // beside the windows there is no room for the list and the panel next to each other: they take turns
    readonly property bool stacked: side && width < 1700
    property bool drill: false               // stacked: the panel is up instead of the list
    readonly property int stackW: 340

    property int page: 0
    property string pane: ""
    property bool inActions: false           // the arrow keys move among the panel's buttons
    readonly property int rowCount: cpane.shownRows.length
    readonly property int actionCount: cpane.actions.length

    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    onShownChanged: { if (!shown) rest(); else keys.forceActiveFocus() }
    function rest() { search.reset(); sub.arranging = false; drill = false; inActions = false; cpane.cursor = -1 }
    function close() {
        if (pinned) { rest(); toWindow() } else Session.hide()
    }
    // pinned: hand the keyboard back to the window that had it (on any monitor), else to the one in the frame
    function toWindow() {
        var last = Windows.get(Windows.lastActive), w = last && last.here && !last.minimized ? last : frame.front
        if (w) Windows.send("activate", w.id)
    }
    // the launcher key while pinned: from a window (also a full-screen one) to the menu, from the menu to the window
    function switchFocus() {
        if (frame.front && frame.front.fullscreen) Windows.send("unfullscreen", frame.front.id)      // it covers the menu
        else if (activeFocus) { close(); return }
        keys.forceActiveFocus()
        keyboardWanted()
    }
    function setPinned(on, screen) {
        if (on) { Registry.screen = screen !== "" ? screen : output; Registry.pinned = true; Session.open() }
        else { Registry.pinned = false; Registry.side = false; Session.hide() }
        Registry.save()
    }
    function nextMonitor() {
        var all = Quickshell.screens, i = all.findIndex(s => s.name === output)
        Registry.screen = all[(i + 1) % all.length].name
        Registry.save()
    }
    Component.onCompleted: { selectFirst(); keys.forceActiveFocus() }

    // ---- menus -------------------------------------------------------------------------
    // a sub-function that only lists apps of some categories is left out while there are none
    readonly property var basePages: Pages.list.map(p => {
        var all = p.subs.filter(s => (!s.need || Panes.have[s.need]) && (!s.cat || Panes.appsOf(s.cat, s.not).length > 0) && !((pinned || Registry.dock || Registry.notify || Registry.clip) && s.name === "Close Interface"))
        return { icon: p.icon, label: p.label, subtitle: p.subtitle, purpose: p.purpose, all: all, subs: Registry.arrange(p.label, all) }
    })
    // the open windows: a tab of its own just before Logout
    readonly property string winLabel: "Windows"
    readonly property string winHome: winLabel + "/Overview"
    readonly property var winPage: {
        var subs = [{ name: "Overview", desc: "Every open window: click one to show it" }].concat(Windows.entries.map(e => ({ name: e.name, desc: "", id: e.id, raw: true })))
        return { icon: "\uf2d2", label: winLabel, subtitle: "APPLICATION SWITCH / QUICK TRANSFER", purpose: "For moving between the open windows.", all: subs, subs: subs }
    }
    readonly property var pages: basePages.slice(0, -1).concat([winPage], basePages.slice(-1))
    readonly property var tabEntries: basePages.slice(0, -1).concat([{ icon: "\uf2d2", label: winLabel }], basePages.slice(-1))
    readonly property var current: pages[Math.max(0, Math.min(page, pages.length - 1))]
    function allKeys() { var out = []; pages.forEach(p => p.all.forEach(s => out.push(p.label + "/" + s.name))); return out }

    function specOf(key) {
        if (key === "Configuration/" + Registry.restoreName) return Registry.restoreSpec()
        if (Panes.specs[key]) return Panes.specs[key]
        if (key === winHome) return { noHide: true }
        if (key.indexOf(winLabel + "/") === 0) {
            var act = (label, what, confirm) => ({ label: label, win: what, id: root.paneWindow, confirm: confirm === true })
            return { noHide: true, actions: [act("Show", "show"), act("Place on the Right", "place"), act("Maximize / Restore", "max"), act("Minimize", "minimize"), act("Close", "close", true)] }
        }
        var p = (basePages || []).filter(x => key.indexOf(x.label + "/") === 0)[0]
        var s = p ? p.all.filter(x => p.label + "/" + x.name === key)[0] : undefined
        return s && s.cat ? Panes.appSpec(s.cat, s.not) : ({})
    }
    function selectFirst() {
        var c = (pages || [])[page]                  // not `current`: that binding still holds the old tab inside onPageChanged
        pane = c && c.subs.length > 0 ? c.label + "/" + c.subs[0].name : ""
    }
    onPageChanged: { inActions = false; drill = false; selectFirst() }
    function leaveActions() { inActions = false; drill = false; cpane.cursor = -1 }
    // the list of installed apps arrives a moment after the start: until something is picked, stay on the first entry
    property bool touched: false
    onBasePagesChanged: if (!touched) selectFirst()

    // ---- windows ------------------------------------------------------------------------
    property string paneWindow: ""           // the window whose page is open
    function windowRows() {
        if (pane === winHome) return Windows.entries.length === 0 ? [["NO OPEN WINDOWS", "", -1, ""]]
            : Windows.entries.map(e => { var w = Windows.get(e.id); return [e.name, w ? (w.activated ? "active" : Windows.stateOf(w)) + "  \u00b7  " + w.output : "", -1, "win:show:" + e.id] })
        var w = Windows.get(paneWindow)
        return w ? [["TITLE", w.title, -1, ""], ["APPLICATION", w.app, -1, ""], ["MONITOR", w.output, -1, ""], ["STATE", Windows.stateOf(w), -1, ""],
                    ["SIZE", w.geo ? w.geo[2] + " \u00d7 " + w.geo[3] : "", -1, ""]] : []
    }
    function windowAction(action, id) {
        var w = Windows.get(id)
        if (!w) return
        if (action === "place") {
            if (!side) setSide(true)
            placeLater.id = id; placeLater.restart()
        } else if (action === "show") {
            // in the frame's monitor a window goes into the frame; elsewhere it is only brought forward
            if (side && w.output === output) Windows.send("place", id, output)
            else Windows.send("activate", id)
            if (!side) close()
        } else if (action === "max") Windows.send(w.maximized ? "unmaximize" : "maximize", id)
        else Windows.send(action, id)
    }
    // the frame has to be reserved before a window is sent into it
    Timer { id: placeLater; property string id; interval: 120; onTriggered: Windows.send("place", id, root.output) }
    function setSide(on) {
        if (on && !Registry.all) Registry.screen = output
        Registry.side = on
        Registry.save()
        keys.forceActiveFocus()
    }
    // windows that open shortly after a program was started from here go into the frame
    property real claimUntil: 0
    Connections {
        target: Windows
        function onOpened(id) { if (root.side && Date.now() < root.claimUntil) Windows.send("place", id, root.output) }
        function onEntriesChanged() { if (root.pane.indexOf(root.winLabel + "/") === 0 && root.pane !== root.winHome && !Windows.get(root.paneWindow)) root.pane = root.winHome }
    }
    onPaneChanged: {
        inActions = false
        if (pane !== Tray.page && Session.views.every(v => v.menu.pane !== Tray.page)) Tray.close()
        var hit = pane.indexOf(winLabel + "/") === 0 && winPage ? winPage.subs.filter(s => winLabel + "/" + s.name === pane)[0] : undefined
        paneWindow = hit && hit.id ? hit.id : ""
    }
    // Super+V: the clipboard history with the newest entry selected, and away again
    function showClips() {
        if (shown && pane === Clips.page && inActions && activeFocus) { afterPick(); return }
        if (side && frame.front && frame.front.fullscreen) Windows.send("unfullscreen", frame.front.id)
        Session.open()
        goTo(Clips.page)
        inActions = true; cpane.cursor = 0
        keys.forceActiveFocus()
        if (side) keyboardWanted()
    }
    function afterPick() { if (side) { rest(); toWindow() } else Session.hide() }
    Connections {
        target: DockModel
        function onStarted() { if (root.shown && DockModel.output === root.output) root.claimUntil = Date.now() + 8000 }
    }
    Connections {
        target: Clips
        function onPicked() { if (root.shown && Session.current() === root) root.afterPick() }
    }
    Connections {
        target: Tray
        function onLeft() { if (root.shown && root.pane === Tray.page && Session.current() === root) cpane.launched() }
    }
    Connections {
        target: Registry
        function onHiddenChanged() { if (Registry.isHidden(root.pane)) Qt.callLater(root.selectFirst) }
    }
    function goTo(key) {
        touched = true
        var tab = key.split("/")[0]
        for (var i = 0; i < pages.length; i++) if (pages[i].label === tab) { page = i; break }
        if (key.indexOf("/") > 0 && allKeys().indexOf(key) >= 0) { pane = key; drill = stacked }
    }

    // ---- keyboard ----------------------------------------------------------------------
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            root.touched = true
            event.accepted = true
            if (event.key === Qt.Key_Escape) {
                if (root.pane === Tray.page && Tray.open !== 0) { Tray.back(); cpane.cursor = root.inActions ? 0 : -1 }
                else if (root.inActions || root.drill) root.leaveActions(); else root.close()
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                if (root.pane === Tray.page && Tray.open !== 0) { Tray.back(); cpane.cursor = root.inActions ? 0 : -1 }
                else if (root.inActions || root.drill) root.leaveActions(); else root.page = (root.page + root.pages.length - 1) % root.pages.length
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                if (root.inActions) cpane.moreCursor(); else root.page = (root.page + 1) % root.pages.length
            } else if (event.key === Qt.Key_Up) root.inActions ? cpane.moveCursor(-1) : sub.step(-1)
            else if (event.key === Qt.Key_Delete && root.inActions) cpane.cutCursor()
            else if (event.key === Qt.Key_Down) root.inActions ? cpane.moveCursor(1) : sub.step(1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.inActions) cpane.activateCursor()
                else { root.drill = root.stacked; if (cpane.actions.length > 0) { root.inActions = true; cpane.cursor = 0 } }
            } else if (event.text.length === 1 && event.text >= " " && event.text !== "\x7f" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) search.begin(event.text)
            else event.accepted = false
        }
    }

    // ---- ground and frame --------------------------------------------------------------
    // the picture in four pieces around the frame, which stays see-through while a window fills it
    Repeater {
        model: root.side ? [[0, 0, 1, 0], [0, 1, 0, 1], [2, 1, 1, 1], [0, 2, 1, 2]] : [[0, 0, 1, 2]]
        Item {
            id: piece
            required property var modelData
            readonly property bool cut: root.side
            x: !cut || modelData[0] === 0 ? 0 : root.frameR
            y: !cut || modelData[1] === 0 ? 0 : modelData[1] === 1 ? root.frameY : root.frameB
            width: !cut || modelData[2] === 1 && modelData[0] === 0 ? root.width : modelData[0] === 0 ? root.frameX : root.width - root.frameR
            height: !cut ? root.height : modelData[1] === 0 ? root.frameY : modelData[1] === 1 ? root.frameB - root.frameY : root.height - root.frameB
            clip: true
            Image { x: -piece.x; y: -piece.y; width: root.width; height: root.height; source: Qt.resolvedUrl("ground.png"); fillMode: Image.PreserveAspectCrop }
        }
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: { search.reset(); keys.forceActiveFocus() } }
    Rectangle {
        anchors.fill: parent
        anchors.margins: Theme.frameMargin
        color: "transparent"
        border.width: Theme.frameWidth
        border.color: Theme.ink
    }
    Repeater {
        model: [[0, 0], [1, 0], [0, 1], [1, 1]]
        Rectangle {
            required property var modelData
            width: Theme.markSize; height: Theme.markSize
            color: Theme.ink
            x: modelData[0] === 0 ? Theme.frameMargin - width / 2 : root.width - Theme.frameMargin - width / 2
            y: modelData[1] === 0 ? Theme.frameMargin - height / 2 : root.height - Theme.frameMargin - height / 2
        }
    }

    // clock with the date under it
    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: root.shown }
    Column {
        visible: chips.x > root.width / 2 + 75 && search.x + search.width < root.width / 2 - 75
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.frameMargin + Theme.pad - (root.low ? 3 : 0)
        spacing: 4
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Theme.ink
            font.family: Theme.font; font.pixelSize: Theme.clockSize; font.letterSpacing: 4
        }
        Text {
            visible: !root.low
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "yyyy.MM.dd")
            color: Theme.inkSoft
            font.family: Theme.font; font.pixelSize: Theme.dateSize; font.letterSpacing: 3
        }
    }
    Row {
        id: chips
        anchors.right: closeChip.visible ? closeChip.left : parent.right
        anchors.rightMargin: closeChip.visible ? 10 : Theme.frameMargin + inset
        y: Theme.frameMargin + Theme.pad
        spacing: 10
        ChipButton {
            visible: Quickshell.screens.length > 1
            text: Tr.t("All Monitors")
            selected: Registry.all
            onClicked: Session.setAll(!Registry.all)
        }
        ChipButton {
            visible: !root.pinned             // pinned over everything would lock the desktop
            text: Tr.t("Windows on the Right")
            selected: root.side
            onClicked: root.setSide(!root.side)
        }
    }
    StatusLine {
        id: status
        // up to the clock, or to the search where the clock has no room
        room: chips.x - 24 - (chips.x > root.width / 2 + 75 && search.x + search.width < root.width / 2 - 75 ? root.width / 2 + 85 : search.x + search.width + 24)
        anchors.right: chips.left
        anchors.rightMargin: chips.width > 0 || closeChip.visible ? 24 : 0
        y: Theme.frameMargin + Theme.pad
        onGo: key => { root.goTo(key); keys.forceActiveFocus() }
    }
    ChipButton {
        id: closeChip
        anchors.right: parent.right
        anchors.rightMargin: Theme.frameMargin + inset
        y: Theme.frameMargin + Theme.pad
        visible: !root.pinned || Quickshell.screens.length > 1 && !Registry.all
        text: root.pinned ? Tr.t("Other Monitor") : Tr.t("Close")
        onClicked: root.pinned ? root.nextMonitor() : root.close()
    }

    // ---- search ------------------------------------------------------------------------
    AppSearch { id: finder; pages: root.pages }
    //   2+3*4 · sqrt(2) · = any qalc expression · 10 km to mi · 100 f to c        > command   runs it in the terminal
    property var calcItem: null
    function calcPlan(q) {
        if (q.charAt(0) === "=") return q.length > 1 ? { expr: q.substring(1), mode: "free" } : null
        if (/^[\d\s.,+\-*\/^()%]+$/.test(q) && /\d\s*[+\-*\/^%]\s*[\d(]|^\(/.test(q)) return { expr: q, mode: "number", unit: "" }
        if (/^(sqrt|cbrt|sin|cos|tan|asin|acos|atan|log|ln|exp|abs|round|floor|ceil)\s*\([\d\s.,+\-*\/^()%]*\d[\d\s.,+\-*\/^()%]*\)$/i.test(q))
            return { expr: q, mode: "number", unit: "" }
        var m = /^(-?[\d.,]+)\s*([^\d\s][^]*?)\s+(?:to|in|as)\s+(\S[^]*)$/i.exec(q)
        if (!m) return null
        var temp = { c: "°C", f: "°F", k: "K", celsius: "°C", fahrenheit: "°F", kelvin: "K" }
        var from = m[2].replace(/^°/, "").toLowerCase(), to = m[3].replace(/^°/, "").toLowerCase()
        if (temp[from] && temp[to]) return { expr: m[1] + " " + temp[from] + " to " + temp[to], mode: "free" }
        return { expr: "(" + m[1] + " " + m[2] + ")/(1 " + m[3] + ")", mode: "number", unit: " " + m[3] }
    }
    Connections {
        target: search
        function onTextChanged() {
            var q = search.text.trim()
            if (root.calcItem && root.calcItem.q !== q) root.calcItem = null
            calcProc.running = false
            if (root.calcPlan(q)) calcDelay.restart(); else calcDelay.stop()
        }
    }
    Timer {
        id: calcDelay
        interval: 200
        onTriggered: {
            var q = search.text.trim(), plan = root.calcPlan(q)
            if (!plan) return
            calcProc.q = q; calcProc.plan = plan
            calcProc.command = Panes.host(["qalc", "-t", "--", plan.expr])
            calcProc.running = true
        }
    }
    Process {
        id: calcProc
        property string q
        property var plan
        stdout: StdioCollector {
            onStreamFinished: {
                if (calcProc.q !== search.text.trim()) return
                var lines = text.split("\n").map(l => l.trim()).filter(l => l !== "")
                var out = lines.length > 0 ? lines[lines.length - 1] : "", plan = calcProc.plan
                if (out === "" || /error|warning|did you mean|unrecognized/i.test(text)) return
                if (plan.mode === "number") {
                    if (!/^[\-−]?[\d.,]+(E[−\-+]?\d+)?$/.test(out)) return
                    out = out.replace("−", "-") + plan.unit
                }
                root.calcItem = { q: calcProc.q, name: "= " + out, value: out, kind: "calc", key: "", loc: "" }
            }
        }
    }
    function searchResults(text) {
        var q = text.trim(), out = []
        if (/^>\s*\S/.test(q)) { var cmd = q.replace(/^>\s*/, ""); return [{ name: cmd, cmd: cmd, kind: "run", key: "", loc: "" }] }
        if (calcItem && calcItem.q === q) out.push(calcItem)
        return out.concat(finder.search(text)).slice(0, 10)
    }
    function searchPick(it) {
        if (it.kind === "calc") Quickshell.clipboardText = it.value
        else if (it.kind === "run") cpane.run(["sh", "-c", it.cmd + "; printf '\\n[%s] press Enter to close' \"$?\"; read -r _"], true, false)
        else if (it.entry) cpane.openEntry(it.entry)
        else goTo(it.key)
    }

    // ---- tabs, sub-functions, panel ----------------------------------------------------
    TopMenu {
        id: tabs
        inset: root.inset
        entries: root.tabEntries
        badges: ({ "Windows": Windows.entries.length, "Communication": Notices.missed.length })
        current: root.page
        onPicked: index => { root.touched = true; root.page = index; keys.forceActiveFocus() }
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.frameMargin; rightMargin: Theme.frameMargin }
        y: tabsY
    }
    readonly property real bottomY: height - Theme.frameMargin - 14 - 56 - 16

    // the frame the windows fill (in the menu's own coordinates)
    readonly property real frameX: stacked ? sub.x + stackW + 24 : sub.x + sub.implicitWidth + 32 + 400 + 24
    readonly property real frameY: tabsY + tabs.implicitHeight + 16
    readonly property real frameR: width - Theme.frameMargin - 20
    readonly property real frameB: height - Theme.frameMargin - 14 - 56 - 14
    readonly property int frameHead: frame.headH
    WindowFrame {
        id: frame
        visible: root.side
        output: root.output
        x: root.frameX; y: root.frameY
        width: root.frameR - x; height: root.frameB - y
    }

    SubMenu {
        id: sub
        x: Theme.frameMargin + inset
        y: tabsY + tabs.implicitHeight + (root.low ? 16 : 28)
        brief: root.low || root.stacked
        listShown: !(root.stacked && root.drill)
        onStepped: name => root.pane = root.current.label + "/" + name
        height: Math.max(0, root.bottomY - y)
        selectedName: root.pane.substring(root.pane.indexOf("/") + 1)
        title: Tr.tab(root.current.label).toUpperCase()
        beside: Tr.beside(root.current.label)
        subtitle: Tr.t(root.current.subtitle)
        purpose: Tr.t(root.current.purpose)
        items: root.current.subs
        hiddenItems: Registry.hiddenSubs(root.current.label, root.current.all)
        onMoved: (name, delta) => Registry.move(root.current.label, root.current.all, name, delta)
        onRestored: name => Registry.restore(root.current.label + "/" + name)
        onActivated: name => { root.touched = true; root.pane = root.current.label + "/" + name; root.drill = root.stacked; keys.forceActiveFocus() }
    }
    ChipButton {
        visible: root.current.label !== root.winLabel && !root.stacked
        x: (root.side ? root.frameX - 24 : root.width - Theme.frameMargin - inset) - width
        y: sub.y + 4
        text: sub.arranging ? Tr.t("Done") : Tr.t("Arrange")
        selected: sub.arranging
        onClicked: sub.arranging = !sub.arranging
    }
    ConsolePane {
        id: cpane
        visible: root.pane !== "" && root.shown && (!root.stacked || root.drill)
        backable: root.stacked
        onBack: { root.leaveActions(); keys.forceActiveFocus() }
        x: root.stacked ? sub.x : sub.x + sub.implicitWidth + 32
        y: sub.y + sub.listTop
        width: root.stacked ? root.stackW : root.side ? 400 : Math.min(680, root.width - x - Theme.frameMargin - inset)
        height: root.bottomY - y
        name: root.pane.substring(root.pane.indexOf("/") + 1)
        rawName: root.paneWindow !== ""
        spec: root.pane !== "" ? root.specOf(root.pane) : ({})
        onRestoreSub: key => Registry.restore(key)
        onRemoveSub: key => Registry.removeSub(key)
        onHideSub: Registry.hide(root.pane)
        liveRows: root.pane.indexOf(root.winLabel + "/") === 0 ? root.windowRows() : root.pane === Tray.page && Tray.wanted ? Tray.rows
                : root.pane === Clips.page && Registry.clip ? Clips.rows : null
        liveActions: root.pane === Tray.page && Tray.wanted ? Tray.actions : root.pane === Clips.page && Registry.clip ? Clips.actions : null
        onWindowAction: (action, id) => root.windowAction(action, id)
        onLaunched: { root.claimUntil = Date.now() + 8000; if (!root.side) root.close() }
        onQuitMenu: root.quitRequested()
    }

    // ---- description of the highlighted sub-function and the keys, at the bottom ----------
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Theme.frameMargin; rightMargin: Theme.frameMargin; bottomMargin: Theme.frameMargin + 14 }
        height: 56
        Rectangle { width: parent.width; height: 2; color: Theme.ink }
        Rectangle { x: inset; y: 20; width: 10; height: 10; color: Theme.ink }
        Text {
            x: inset + 24; y: 14
            text: root.current.label === root.winLabel && sub.curName !== "Overview" ? sub.curName : Tr.t(sub.curName)
            color: Theme.ink
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 1; font.bold: true; font.letterSpacing: 1
        }
        Text {
            x: inset + 24; y: 34
            width: root.narrow ? 250 : 420
            elide: Text.ElideRight
            text: sub.curDesc !== "" ? Tr.t(sub.curDesc) : root.current.label === root.winLabel ? ((Windows.byName(sub.curName) || {}).title || "") : ""
            color: Theme.inkSoft
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }
        Rectangle { x: strip.x - 20; y: 12; width: 1; height: 36; color: Theme.ink }
        WindowStrip {
            id: strip
            x: root.inset + (root.narrow ? 310 : 490); y: 16
            width: hints.x - x - 30; height: 28
            onPicked: id => root.windowAction("show", id)
        }
        Row {
            id: hints
            anchors.right: parent.right
            anchors.rightMargin: inset
            y: 22
            spacing: 22
            Repeater {
                model: root.inActions ? [["↑↓", "SELECT"], ["ENTER", "CONFIRM"], ["ESC", "BACK"]]
                     : (root.narrow ? [] : [["←→", "TAB"], ["↑↓", "SELECT"]]).concat([["ENTER", "OPEN"], ["A-Z", "SEARCH"], ["ESC", root.pinned ? "WINDOW" : "CLOSE"]])
                Row {
                    id: hint
                    required property var modelData
                    spacing: 7
                    Rectangle {
                        width: hk.implicitWidth + 10; height: 18
                        color: Theme.ink
                        Text { id: hk; anchors.centerIn: parent; text: hint.modelData[0]; color: Theme.paper; font.family: Theme.font; font.pixelSize: Theme.smallFontSize }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Tr.t(hint.modelData[1]); color: Theme.ink; font.family: Theme.font; font.pixelSize: Theme.smallFontSize; font.letterSpacing: 1 }
                }
            }
        }
    }

    // a press outside the search box clears it
    MouseArea {
        anchors.fill: parent
        z: 40
        enabled: search.text !== ""
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => { search.reset(); mouse.accepted = false }
    }
    SearchBox {
        id: search
        x: Theme.frameMargin + inset
        y: Theme.frameMargin + Theme.pad
        z: 50
        results: root.searchResults(search.text)
        onPicked: item => root.searchPick(item)
        onCleared: keys.forceActiveFocus()
    }
}
