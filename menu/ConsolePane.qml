import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Right-hand panel for a sub-function: dark title bar, key / value rows (optional
// percent bars, optional click command), an optional text field and action buttons.
// Opening wipes the bar in and brings the rows in one after another.
Item {
    id: root
    property string name
    property bool rawName: false             // a window's name, not one of the menu's
    property var spec: ({})

    property var rows: []            // [[key, value, pct, click]]
    property var liveRows: null      // rows that follow something on their own (the open windows) instead of a script
    readonly property var shownRows: liveRows !== null ? liveRows : rows
    signal windowAction(string action, string id)
    property var liveActions: null   // the same for the buttons (the tray)
    readonly property var actions: liveActions !== null ? liveActions : spec.actions ? spec.actions : []
    onActionsChanged: if (cursor >= actions.length) cursor = actions.length - 1
    readonly property bool hasInput: spec.input !== undefined
    readonly property int rowH: 28
    readonly property bool slim: width < 380
    readonly property real actsFull: actions.length > 0 ? actions.length * 38 - 10 : 0
    // the buttons may take what the rows leave, and at least 60 % of the panel when both are long
    readonly property real actsH: Math.min(actsFull, Math.max(root.height * 0.6, root.height - 60 - (spec.notices ? 160 : 0) - shownRows.length * rowH - (hasInput ? 40 : 0)))
    property bool backable: false            // it stands in the place of the list: its title leads back there
    signal back()
    signal hideSub()                         // the "-" in the title bar: take this sub-function out of its menu
    signal restoreSub(string key)            // "Restore ..." button of the Restore Functions sub-function
    signal removeSub(string key)             // its "-": remove that hidden sub-function for good
    signal launched()                        // a window is about to open: the menu closes
    signal quitMenu()
    property bool hideArmed: false
    property int cursor: -1                  // action highlighted from the keyboard

    function moveCursor(d) {
        if (actions.length === 0) return
        cursor = Math.max(0, Math.min(actions.length - 1, cursor + d))
        var b = buttons.itemAt(cursor)
        if (b) { if (b.y < acts.contentY) acts.contentY = b.y; else if (b.y + b.height > acts.contentY + acts.height) acts.contentY = b.y + b.height - acts.height }
    }
    // the arrow of a button, with the right arrow key; false: it has none
    function moreCursor() { var a = actions[cursor]; if (!a || !a.more) return false; a.more(); cursor = 0; return true }
    function cutCursor() { var a = actions[cursor]; if (a && a.cut) a.cut() }         // Delete
    function activateCursor() { var b = cursor >= 0 ? buttons.itemAt(cursor) : null; if (b) b.trigger() }

    // clicking the result itself refreshes it (rows with their own click command, buttons and the text field keep theirs)
    MouseArea {
        anchors.fill: parent
        z: -1
        cursorShape: root.spec.script !== undefined ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.refresh()
    }

    // ---- running things -------------------------------------------------------------
    // delay: ms before the panel refreshes after a quiet command (the action's own, else the spec's, else 700;
    // 0: refresh as soon as the command has finished)
    function run(cmd, term, quiet, delay) {
        if (term) cmd = ["cosmic-term", "--"].concat(cmd)
        if (!quiet) { Quickshell.execDetached(Panes.host(cmd)); root.launched(); return }
        var wait = delay !== undefined ? delay : (spec.delay !== undefined ? spec.delay : 700)
        if (wait === 0) { runner.running = false; runner.command = Panes.host(cmd); runner.running = true; return }
        Quickshell.execDetached(Panes.host(cmd))
        later.interval = wait; later.restart()
    }
    function openEntry(e) {
        var cmd = e.runInTerminal ? ["cosmic-term", "--"].concat(e.command) : e.command
        Quickshell.execDetached({ command: Panes.host(cmd), workingDirectory: e.workingDirectory || Panes.home })
        root.launched()
    }

    Process {
        id: runner
        onExited: root.refresh()
    }

    function clickRow(cmd) {
        if (cmd.indexOf("win:") === 0) { var w = cmd.split(":"); root.windowAction(w[1], w[2]); return }
        if (cmd.indexOf("term:") === 0) run(["sh", "-c", cmd.substring(5)], true, false)
        else run(["sh", "-c", cmd], false, !/^(xdg-open|cosmic-|steam) ?/.test(cmd))      // the others open no window
    }

    Timer { id: later; interval: 700; onTriggered: root.refresh() }

    // ---- data ----------------------------------------------------------------------
    // Every refresh starts its own process, tagged with a generation number. Output that
    // arrives for an older generation (you switched panels meanwhile) is thrown away,
    // so a slow script can never overwrite the panel that is showing now.
    property int gen: 0
    property var current: null

    function refresh() {
        gen++
        if (current) { current.running = false; current = null }
        if (!spec.script) return
        var p = procComp.createObject(root, {
            gen: gen,
            command: Panes.host(["sh", Panes.script(spec.script)]).concat(spec.args ? spec.args : [])
        })
        current = p
        p.running = true
        p.destroy(90000)           // slow ones (checkupdates on a slow mirror, the self check) need well over 20 s
    }

    function accept(g, text) {
        if (g !== gen || !spec.script) return
        var out = []
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
            if (lines[i] === "") continue
            var c = lines[i].split("\t")
            out.push([c[0] ? c[0] : "", c[1] ? c[1] : "",
                      (c.length > 2 && c[2] !== "") ? Number(c[2]) : -1,
                      c.length > 3 ? c.slice(3).join("\t") : ""])     // the click command may hold a quoted TAB
        }
        rows = out
    }

    onSpecChanged: {
        hideArmed = false
        cursor = -1
        gen++                      // anything still running belongs to the previous panel
        rows = spec.rows ? spec.rows : []
        wipe.restart()
        refresh()
    }

    Component {
        id: procComp
        Process {
            id: p
            property int gen: 0
            stdout: StdioCollector {
                onStreamFinished: root.accept(p.gen, text)
            }
        }
    }

    Timer {
        interval: root.spec.interval ? root.spec.interval : 1000
        running: root.visible && root.spec.script !== undefined && root.spec.interval > 0
        repeat: true
        onTriggered: root.refresh()
    }

    // ---- title bar -------------------------------------------------------------------
    Item {
        id: head
        width: parent.width
        height: 30

        Rectangle {
            id: bar
            property real part: 0            // a share, not a width: the panel may still get its size while this runs
            height: parent.height
            width: head.width * part
            color: Theme.ink
        }

        Text {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: (root.backable ? "\u2039 " : "") + (root.rawName ? root.name : Tr.t(root.name))
            color: Theme.paper
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.bold: true
            font.letterSpacing: 1
            opacity: bar.width > 80 ? 1 : 0
        }

        MouseArea { anchors.fill: parent; enabled: root.backable; cursorShape: Qt.PointingHandCursor; onClicked: root.back() }

        // "-": hide this sub-function (second click confirms)
        Rectangle {
            id: hideBtn
            visible: root.name !== Registry.restoreName && !root.spec.noHide      // the way back must stay
            anchors.right: parent.right
            anchors.rightMargin: root.spec.script !== undefined ? 36 : 8
            anchors.verticalCenter: parent.verticalCenter
            width: root.hideArmed ? hideText.implicitWidth + 14 : 18; height: 18
            color: (hideHit.containsMouse || root.hideArmed) ? Theme.accent : "transparent"
            border.width: 1
            border.color: Theme.paper
            opacity: bar.width > head.width - 40 ? 1 : 0
            Text {
                id: hideText
                anchors.centerIn: parent
                text: root.hideArmed ? Tr.t("Hide?") : "\u2212"
                color: Theme.paper
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
            }
            MouseArea {
                id: hideHit
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!root.hideArmed) { root.hideArmed = true; hideDisarm.restart(); return }
                    root.hideArmed = false
                    root.hideSub()
                }
                onExited: if (root.hideArmed) hideDisarm.restart()
            }
            Timer { id: hideDisarm; interval: 2500; onTriggered: root.hideArmed = false }
        }

        // refresh
        Text {
            visible: root.spec.script !== undefined
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "↻"
            color: Theme.paper
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 2
            opacity: bar.width > head.width - 40 ? 1 : 0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: root.refresh()
            }
        }
    }

    NumberAnimation {
        id: wipe
        target: bar
        property: "part"
        from: 0
        to: 1
        duration: Theme.hoverMs * 2
        easing.type: Easing.OutCubic
    }

    // ---- rows ------------------------------------------------------------------------
    Flickable {
        id: flick
        y: head.height + 8
        width: parent.width
        height: Math.min(col.height, Math.max(0, root.height - head.height - 8 - lower.height - (lower.height > 0 ? 12 : 0)))
        contentHeight: col.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: col
            width: flick.width

            Repeater {
                model: root.shownRows.length

                Item {
                    id: line
                    required property int index
                    readonly property var r: root.shownRows[index] ? root.shownRows[index] : ["", "", -1, ""]
                    readonly property bool clickable: r[3] !== undefined && r[3] !== ""
                    width: col.width
                    height: root.rowH
                    opacity: 0
                    x: 14

                    SequentialAnimation {
                        id: reveal
                        PauseAnimation { duration: Math.min(line.index, 14) * 35 }
                        ParallelAnimation {
                            NumberAnimation { target: line; property: "opacity"; to: 1; duration: Theme.hoverMs }
                            NumberAnimation { target: line; property: "x"; to: 0; duration: Theme.hoverMs; easing.type: Easing.OutCubic }
                        }
                    }
                    Component.onCompleted: reveal.start()

                    // hover bar for rows that can be clicked
                    Rectangle {
                        height: parent.height - 1
                        width: rowHit.containsMouse && line.clickable ? parent.width : 0
                        color: Theme.ink
                        Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
                    }

                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.paperDark }

                    readonly property color fg: (line.clickable && rowHit.containsMouse) ? Theme.paper : Theme.ink

                    Text {
                        id: key
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, line.r[2] >= 0 && !root.slim ? parent.width * 0.42 - 16 : parent.width * (0.45))
                        elide: Text.ElideRight
                        text: Tr.row(line.r[0])
                        color: line.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        font.letterSpacing: 1
                    }

                    // percent bar; in a narrow panel a line under the row, where it cannot meet the texts
                    Rectangle {
                        visible: line.r[2] >= 0
                        x: root.slim ? 0 : parent.width * 0.42
                        y: root.slim ? parent.height - 3 : (parent.height - height) / 2
                        width: root.slim ? parent.width : parent.width * 0.22
                        height: root.slim ? 3 : 8
                        color: Theme.paperDark

                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, Math.min(100, line.r[2])) / 100
                            color: Theme.ink
                            Behavior on width { NumberAnimation { duration: Theme.hoverMs } }
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: line.r[2] >= 0 && !root.slim ? parent.width * 0.32 : Math.max(0, parent.width - key.width - (root.slim ? 28 : 40))
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                        text: Tr.row(line.r[1])
                        color: line.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                    }

                    MouseArea {
                        id: rowHit
                        anchors.fill: parent
                        hoverEnabled: line.clickable
                        enabled: line.clickable
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clickRow(line.r[3])
                    }
                }
            }
        }
    }

    NierScrollBar { view: flick; x: root.width + 4; y: flick.y; height: flick.height }

    Component {
        id: fieldBox

        Item {
            Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Theme.ink }
            Rectangle {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 10
                color: Theme.ink
            }

            TextInput {
                id: field
                x: 32
                width: parent.width - 44
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.ink
                selectionColor: Theme.ink
                selectedTextColor: Theme.paper
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                clip: true
                onAccepted: {
                    var t = field.text.trim()
                    if (t === "") return
                    var inp = root.spec.input
                    root.run(inp.cmd.concat([t]), inp.term === true, true)
                    field.text = ""
                }

                Text {
                    visible: field.text === "" && !field.activeFocus
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.spec.input ? Tr.t(root.spec.input.placeholder) : ""
                    color: Theme.inkSoft
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }
            }
        }
    }

    // ---- calendar (the Calendar sub-function): in the middle of the result window ----
    CalendarBox {
        id: calBox
        visible: root.spec.calendar === true
        anchors.horizontalCenter: parent.horizontalCenter
        y: head.height + 24
    }

    // ---- notifications (the Notifications sub-function) ----
    NoticeBox {
        id: noticeBox
        visible: root.spec.notices === true
        y: flick.y + flick.height
        width: parent.width
        room: Math.max(0, root.height - y - root.actsH - 12)
        onOpened: root.launched()
    }

    // ---- text field + actions ------------------------------------------------------------
    Column {
        id: lower
        y: Math.max(flick.y + flick.height, calBox.visible ? calBox.y + calBox.height + 20 : 0, noticeBox.visible ? noticeBox.y + noticeBox.height : 0) + ((root.hasInput || root.actions.length > 0) ? 12 : 0)
        width: parent.width
        spacing: 10
        height: (root.hasInput ? 30 : 0) + root.actsH + (root.hasInput && root.actions.length > 0 ? 10 : 0)

        // text field (only created for panels that have one)
        Item {
            visible: root.hasInput
            width: lower.width
            height: root.hasInput ? 30 : 0

            Loader {
                anchors.fill: parent
                active: root.hasInput
                sourceComponent: fieldBox
            }
        }

        Flickable {
            id: acts
            width: lower.width
            height: root.actsH
            contentHeight: actCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            Column {
                id: actCol
                width: acts.width - (acts.interactive ? 16 : 0)
                spacing: 10
                Repeater {
                    id: buttons
                    model: root.actions

                    Item {
                        id: btn
                        required property var modelData
                        required property int index
                        property bool armed: false
                        property bool rmArmed: false
                        readonly property bool lit: hit.containsMouse || armed || rmArmed || root.cursor === index
                        width: actCol.width
                        height: 28
                        opacity: modelData.off ? 0.5 : 1

                        function trigger() {
                            var a = btn.modelData
                            if (a.off) return
                            if (a.confirm && !btn.armed) { btn.armed = true; disarm.restart(); return }
                            btn.armed = false
                            if (a.quitMenu) root.quitMenu()
                            else if (a.call) a.call()
                            else if (a.restoreKey !== undefined) root.restoreSub(a.restoreKey)
                            else if (a.entry) root.openEntry(a.entry)
                    else if (a.win) root.windowAction(a.win, a.id)
                            else if (a.page) root.run(["cosmic-settings", a.page], false, false)
                            else root.run(a.cmd, a.term === true, a.quiet === true, a.delay)
                        }

                        Timer { id: disarm; interval: 3000; onTriggered: btn.armed = false }
                        Timer { id: rmDisarm; interval: 4000; onTriggered: btn.rmArmed = false }

                        Rectangle { anchors.fill: parent; color: Theme.paperDark }
                        Rectangle {
                            height: parent.height
                            width: btn.lit ? parent.width : 0
                            color: Theme.ink
                            Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
                        }
                        Rectangle {
                            visible: !pic.visible
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10; height: 10
                            color: btn.lit ? Theme.paper : Theme.ink
                        }
                        // the icon of a program in the tray, on a dark square and in the one tone, as in the dock
                        Rectangle {
                            id: pic
                            readonly property string from: btn.modelData.tray !== undefined ? Tray.source(btn.modelData.tray) : btn.modelData.thumb ? "file://" + btn.modelData.thumb : ""
                            visible: from !== ""
                            x: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22
                            color: btn.lit ? Theme.panel : Theme.ink
                            IconImage { id: glyph; visible: false; anchors.centerIn: parent; implicitSize: btn.modelData.thumb ? 20 : 16; source: pic.from; asynchronous: true }
                            MultiEffect { anchors.fill: glyph; source: glyph; colorization: 1; colorizationColor: "#efe2b6"; contrast: 0.25; brightness: btn.lit ? -0.35 : 0.16 }
                        }
                        Text {
                            x: pic.visible ? 34 : 30
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property string label: btn.modelData.raw || btn.modelData.entry ? btn.modelData.label : Tr.t(btn.modelData.label)
                            width: parent.width - x - (btn.modelData.more || btn.modelData.cut ? 32 : 8)
                            fontSizeMode: btn.modelData.cut ? Text.FixedSize : Text.HorizontalFit; minimumPixelSize: 9
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: btn.rmArmed ? Tr.t("Remove for good?  Click \u2212 again to confirm") : btn.armed ? Tr.t("Click again to confirm:") + "  " + label : label
                            color: btn.lit ? Theme.paper : Theme.ink
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            font.letterSpacing: 1
                            Behavior on color { ColorAnimation { duration: Theme.hoverMs } }
                        }
                        MouseArea {
                            id: hit
                            anchors.fill: parent
                            hoverEnabled: !btn.modelData.off
                            cursorShape: btn.modelData.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                            acceptedButtons: btn.modelData.more ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                            onClicked: mouse => mouse.button === Qt.RightButton ? btn.modelData.more() : btn.trigger()
                            onExited: if (btn.armed) disarm.restart()
                        }
                        // the arrow: what else there is (the menu of a program in the tray, a submenu); or a "-" that takes it out
                        Rectangle {
                            visible: btn.modelData.more !== undefined || btn.modelData.cut !== undefined
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18
                            color: arrow.containsMouse ? Theme.paper : "transparent"
                            border.width: 1
                            border.color: btn.lit || arrow.containsMouse ? Theme.paper : Theme.ink
                            Text { anchors.centerIn: parent; text: btn.modelData.cut ? "\u2212" : "\u203a"; color: arrow.containsMouse ? Theme.ink : btn.lit ? Theme.paper : Theme.ink; font.family: Theme.font; font.pixelSize: Theme.fontSize }
                            MouseArea { id: arrow; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.modelData.cut ? btn.modelData.cut() : btn.modelData.more() }
                        }
                        // "-": take a registered application out of this list / remove a hidden sub-function for good
                        Rectangle {
                            visible: btn.modelData.removeKey !== undefined
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18
                            color: (rm.containsMouse || btn.rmArmed) ? Theme.accent : "transparent"
                            border.width: 1
                            border.color: btn.lit ? Theme.paper : Theme.ink
                            Text {
                                anchors.centerIn: parent
                                text: "\u2212"
                                color: btn.lit ? Theme.paper : Theme.ink
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize
                            }
                            MouseArea {
                                id: rm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!btn.rmArmed) { btn.rmArmed = true; rmDisarm.restart(); return }
                                    btn.rmArmed = false
                                    root.removeSub(btn.modelData.removeKey)
                                }
                                onExited: if (btn.rmArmed) rmDisarm.restart()
                            }
                        }
                    }
                }
            }
            NierScrollBar { view: acts; parent: acts; anchors.right: parent.right; height: acts.height }
        }
    }
}
