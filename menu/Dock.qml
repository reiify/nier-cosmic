import Quickshell
import Quickshell.Wayland
import QtQuick

// The dock of one monitor, after the help line at the bottom of the game's menus: a light plate with a double bar on
// the left, plates for the apps and, on the right, what the one under the pointer is. It gives way to windows that
// reach it and to the menu beside them, until the pointer touches the bottom edge. Under the menu over everything it stays away.
PanelWindow {
    id: dock
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "nier-dock"
    exclusionMode: ExclusionMode.Ignore
    anchors.bottom: true
    implicitWidth: Math.max(plate.width + 40, 400)
    implicitHeight: 380                   // room for the list of a right click; only the parts in the mask take the pointer
    color: "transparent"
    mask: Region { Region { item: plateHit } Region { item: edge } Region { item: listHit } }

    readonly property string output: screen ? screen.name : ""
    // many apps on a small screen: first the text goes, then the plates move closer
    readonly property int plates: DockModel.items.length + 2
    readonly property real space: (screen ? screen.width : 1920) - 60
    readonly property bool wordy: plates * 50 + 18 + 198 + 42 <= space
    readonly property real gap: wordy ? 8 : Math.max(2, Math.min(8, (space - 60 - plates * 42) / (plates + 1)))
    readonly property bool menuUp: Session.covers(output)
    readonly property bool barred: menuUp && !Registry.side && !Registry.pinned       // the menu is over everything
    readonly property bool covered: {
        if (!screen) return false
        var x0 = (screen.width - plate.width) / 2, x1 = x0 + plate.width, y0 = screen.height - plate.height - 14
        return Windows.list.some(w => w.output === output && w.here && !w.minimized && w.geo && w.geo[0] < x1 && w.geo[0] + w.geo[2] > x0 && w.geo[1] + w.geo[3] > y0)
    }
    readonly property bool wanted: over.hovered || list.item !== null || Session.peeking
    property bool out: true
    readonly property bool should: !barred && (wanted || !menuUp && !covered)
    onShouldChanged: should ? (leave.stop(), out = true) : leave.restart()
    Timer { id: leave; interval: dock.barred ? 0 : 450; onTriggered: dock.out = dock.should }

    SystemClock { id: clock; precision: SystemClock.Minutes; enabled: dock.out }

    // a pinned menu cannot be closed: there the button moves the keyboard to it and back
    function menu() {
        var v = Session.views.find(x => x.menu.output === output)
        if (!Session.shown) Session.open(); else if (!Registry.pinned) Session.hide(); else if (v) v.menu.switchFocus()
    }

    property var hoverItem: null
    property string hoverText: ""
    property real hoverAt: 0
    function under(it, text, item) {       // what the pointer is on
        if (it.hovered) { hoverAt = it.mapToItem(all, it.width / 2, 0).x; hoverText = text; hoverItem = item }
        else if (item ? hoverItem === item : hoverText === text) { hoverText = ""; hoverItem = null }
    }
    readonly property string line1: hoverItem ? hoverItem.name : hoverText !== "" ? Tr.t(hoverText) : ""
    readonly property string line2: {
        if (hoverText !== "") return hoverText === "Menu" ? (Notices.missed.length > 0 ? Tr.row(Notices.missed.length + (Notices.missed.length === 1 ? " notification" : " notifications")) : Tr.t("Open the NieR menu")) : Tr.t("Every workspace at a glance")
        if (!hoverItem) return ""
        var n = DockModel.windowsOf(hoverItem.key).length
        return n === 0 ? Tr.t("Click to start") : Tr.row(n + (n === 1 ? " window" : " windows"))
    }

    Item {
        id: all
        anchors.fill: parent
        HoverHandler { id: over; onHoveredChanged: if (!hovered) closeList.restart(); else closeList.stop() }
        Timer { id: closeList; interval: 500; onTriggered: list.item = null }

        Item { id: edge; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: dock.barred ? 0 : 3 }
        Item { id: plateHit; x: plate.x; y: plate.y; width: dock.out ? plate.width : 0; height: dock.out ? parent.height - plate.y : 0 }
        Item { id: listHit; x: list.x; y: list.y; width: list.item ? list.width : 0; height: list.item ? list.height + 12 : 0 }

        // offset lines on the right and below, as on the game's panels
        Rectangle { x: plate.x + 4; y: plate.y + 4; width: plate.width; height: plate.height; color: Theme.inkSoft; opacity: 0.55 }
        Rectangle {
            id: plate
            anchors.horizontalCenter: parent.horizontalCenter
            y: dock.out ? parent.height - height - 14 : parent.height + 8
            Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            width: row.width + 24 + 18
            height: 66
            color: Theme.panel

            Rectangle { width: 9; height: parent.height; color: Theme.ink }
            Rectangle { x: 13; width: 2; height: parent.height; color: Theme.ink }
            Rectangle { anchors { right: parent.right; bottom: parent.bottom; margins: 5 } width: 7; height: 7; color: Theme.ink }

            Row {
                id: row
                x: 28; y: 9
                spacing: dock.gap
                DockItem { id: first; glyph: "\uf0c9"; count: Notices.missed.length; active: Session.shown; onClicked: dock.menu(); onHoveredChanged: dock.under(first, "Menu", null) }
                Rectangle { width: 1; height: 42; color: Theme.inkSoft; opacity: 0.6 }
                Repeater {
                    model: DockModel.items
                    DockItem {
                        id: it
                        required property var modelData
                        readonly property var wins: DockModel.windowsOf(modelData.key)
                        icon: modelData.entry && modelData.entry.icon ? modelData.entry.icon : "application-x-executable"
                        count: wins.length
                        active: wins.some(w => w.activated)
                        asleep: wins.length > 0 && wins.every(w => w.minimized)
                        onHoveredChanged: { dock.under(it, "", modelData); if (hovered) DockModel.output = dock.output }
                        onClicked: { list.item = null; DockModel.click(modelData) }
                        onMiddleClicked: { list.item = null; DockModel.start(modelData) }
                        onRightClicked: { list.at = it.mapToItem(all, it.width / 2, 0).x; list.item = list.item && list.item.key === modelData.key ? null : modelData }
                    }
                }
                Rectangle { width: 1; height: 42; color: Theme.inkSoft; opacity: 0.6 }
                DockItem { id: last; glyph: "\uf009"; onClicked: Quickshell.execDetached(Panes.host(["cosmic-workspaces"])); onHoveredChanged: dock.under(last, "Workspaces", null) }
                Item {
                    visible: dock.wordy
                    width: 190; height: 42
                    Text {
                        x: 8; y: 3
                        width: parent.width - 14
                        elide: Text.ElideRight
                        text: dock.line1
                        color: Theme.ink
                        font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true; font.letterSpacing: 1
                    }
                    Text {
                        x: 8; y: 22
                        width: parent.width - 14
                        elide: Text.ElideRight
                        text: dock.line2
                        color: Theme.inkSoft
                        font.family: Theme.font; font.pixelSize: Theme.smallFontSize
                    }
                    // the pointer is on nothing: time, keyboard layout, date, battery
                    Row {
                        visible: dock.line1 === ""
                        x: 8; y: 1
                        height: 20
                        spacing: 9
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            color: Theme.ink
                            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true; font.letterSpacing: 2
                        }
                        LayoutKey { anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            visible: Status.busy
                            anchors.verticalCenter: parent.verticalCenter
                            text: (Status.mic.length > 0 ? Status.micSign + " " : "") + (Status.camera.length > 0 ? Status.cameraSign : "")
                            color: Theme.accent
                            font.family: Theme.font; font.pixelSize: 17
                        }
                    }
                    Row {
                        visible: dock.line1 === ""
                        x: 8; y: 24
                        spacing: 9
                        Text { text: Status.day(clock.date); color: Theme.inkSoft; font.family: Theme.font; font.pixelSize: Theme.smallFontSize }
                        Text {
                            visible: Status.battery !== null && !Status.battery.plugged
                            text: Status.battery ? Status.battery.level + "%" : ""
                            color: Status.low ? Theme.accent : Theme.inkSoft
                            font.family: Theme.font; font.pixelSize: Theme.smallFontSize
                        }
                    }
                }
            }
        }

        // the name over a plate, when there is no room for the text at the end
        Rectangle {
            visible: !dock.wordy && dock.out && list.item === null && (dock.hoverItem !== null || dock.hoverText !== "")
            x: Math.max(4, Math.min(parent.width - width - 4, dock.hoverAt - width / 2)); y: plate.y - height - 6
            width: tipText.implicitWidth + 18; height: 24
            color: Theme.ink
            Text { id: tipText; anchors.centerIn: parent; text: dock.line1; color: Theme.paper; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.letterSpacing: 1 }
        }

        // right click: its windows and what can be done with the app
        Item {
            id: list
            property var item: null
            property real at: 0
            property bool sure: false
            onItemChanged: sure = false
            readonly property bool kept: item !== null && Registry.dockApps.concat(DockModel.kept).some(k => DockModel.keyOf(k) === item.key) && DockModel.items.some(i => i.key === item.key && i.kept)
            readonly property var rows: {
                if (!item) return []
                var w = DockModel.windowsOf(item.key), out = []
                w.slice(0, 4).forEach(x => out.push({ t: x.title !== "" ? x.title : item.name, run: () => Windows.send("activate", x.id) }))
                if (item.entry) out.push({ t: w.length > 0 ? Tr.t("New Window") : Tr.t("Start"), run: () => DockModel.start(item) })
                out.push(kept ? { t: Tr.t("Remove from Dock"), run: () => DockModel.keep(item.key, false) } : { t: Tr.t("Keep in Dock"), run: () => DockModel.keep(item.key, true) })
                if (kept) out.push({ t: Tr.t("Move Left"), stay: true, run: () => DockModel.move(item.key, -1) }, { t: Tr.t("Move Right"), stay: true, run: () => DockModel.move(item.key, 1) })
                if (w.length > 0) out.push({ t: sure ? Tr.t("Click again to close") : w.length > 1 ? Tr.t("Close All Windows") : Tr.t("Close Window"), stay: !sure,
                                             run: () => { if (!sure) sure = true; else w.forEach(x => Windows.send("close", x.id)) } })
                return out
            }
            visible: item !== null && dock.out
            width: 250
            height: col.height + 38
            x: Math.max(4, Math.min(parent.width - width - 8, at - width / 2))
            y: plate.y - height - 10

            Rectangle { x: 4; y: 4; width: parent.width; height: parent.height; color: Theme.inkSoft; opacity: 0.55 }
            Rectangle { anchors.fill: parent; color: Theme.panel }
            Rectangle {
                width: parent.width; height: 26
                color: Theme.ink
                Text {
                    x: 10; width: parent.width - 20
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: list.item ? list.item.name : ""
                    color: Theme.paper
                    font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true; font.letterSpacing: 1
                }
            }
            Column {
                id: col
                x: 6; y: 32
                spacing: 4
                Repeater {
                    model: list.rows
                    Item {
                        id: line
                        required property var modelData
                        width: list.width - 12; height: 26
                        Rectangle { anchors.fill: parent; color: Theme.paperDark }
                        Rectangle {
                            height: parent.height; width: lineHit.containsMouse ? parent.width : 0
                            color: Theme.ink
                            Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
                        }
                        Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; color: lineHit.containsMouse ? Theme.paper : Theme.ink }
                        Text {
                            x: 22; width: parent.width - 28
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: line.modelData.t
                            color: lineHit.containsMouse ? Theme.paper : Theme.ink
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        }
                        MouseArea {
                            id: lineHit
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { var stay = line.modelData.stay === true; line.modelData.run(); if (!stay) list.item = null }
                        }
                    }
                }
            }
        }
    }
}
