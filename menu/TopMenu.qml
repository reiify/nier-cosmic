import Quickshell
import QtQuick

// Tab row with a solid rule and a dotted band underneath, edge to edge.
Item {
    id: root
    implicitHeight: Theme.menuH + Theme.ruleGap + 2 + Theme.bandH

    property int current: -1
    property var badges: ({})           // label -> count shown as "(N)"
    signal picked(int index)

    property var entries: []

    property int inset: Theme.tabInset
    // as roomy as the width allows: names with air, names close together, or only the signs
    FontMetrics { id: fm; font.family: Theme.font; font.pixelSize: Theme.fontSize }
    function need(spacing, around) {
        return entries.reduce((sum, e) => {
            var t = Tr.tab(e.label).toUpperCase() + (badges[e.label] > 0 ? " (" + badges[e.label] + ")" : "")
            return sum + around + fm.advanceWidth(t) + spacing * t.length
        }, 0)
    }
    readonly property real room: width - inset * 2
    readonly property int density: need(2, 58) + 18 * (entries.length - 1) <= room ? 0 : need(1, 40) + 8 * (entries.length - 1) <= room ? 1 : 2
    property real sumW: 0
    function recalc() { var s = 0; for (var i = 0; i < rep.count; i++) { var it = rep.itemAt(i); if (it) s += it.width } sumW = s }

    // the gaps stretch so the row spans the full width
    Row {
        x: root.inset
        spacing: Math.max(6, (root.room - root.sumW) / Math.max(1, rep.count - 1))
        Repeater {
            id: rep
            model: root.entries
            onItemAdded: root.recalc()
            MenuItem {
                id: tab
                required property var modelData
                required property int index
                icon: modelData.icon
                label: Tr.tab(modelData.label)
                density: root.density
                badge: root.badges[modelData.label] > 0 ? "(" + root.badges[modelData.label] + ")" : ""
                selected: root.current === index
                onClicked: root.picked(index)
                onWidthChanged: root.recalc()
                onHoveredChanged: if (hovered) { tip.at = tab.mapToItem(root, tab.width / 2, 0).x; tip.text = named ? "" : label } else tip.text = ""
            }
        }
    }
    // the name of a tab that shows only its sign
    Rectangle {
        id: tip
        property string text: ""
        property real at: 0
        z: 5
        visible: text !== ""
        x: Math.max(4, Math.min(root.width - width - 4, at - width / 2))
        y: Theme.menuH + 6
        width: tipText.implicitWidth + 16; height: 22
        color: Theme.ink
        Text { id: tipText; anchors.centerIn: parent; text: tip.text.toUpperCase(); color: Theme.paper; font.family: Theme.font; font.pixelSize: Theme.smallFontSize + 1; font.letterSpacing: 1 }
    }

    // solid rule
    Rectangle {
        y: Theme.menuH + Theme.ruleGap
        width: parent.width
        height: 2
        color: Theme.ink
    }

    // dotted band
    Image {
        y: Theme.menuH + Theme.ruleGap + 2
        width: parent.width
        height: Theme.bandH
        source: "file://" + Quickshell.shellPath("band.png")
        fillMode: Image.Tile
    }
}
