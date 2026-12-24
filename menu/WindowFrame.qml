import QtQuick

// The frame on the right: a title bar for the window in front and an outline around the place the windows fill.
Item {
    id: root
    property string output
    readonly property int headH: 30
    // the maximized windows of this monitor's current workspace lie in the frame, one above the other
    readonly property var inside: Windows.list.filter(w => w.output === output && w.here && !w.minimized && (w.maximized || w.fullscreen))
    readonly property var front: inside.reduce((a, w) => a === null || w.activated || (!a.activated && w.used > a.used) ? w : a, null)
    readonly property int index: front ? inside.findIndex(w => w.id === front.id) : -1
    function step(d) { if (inside.length > 1) Windows.send("activate", inside[(index + d + inside.length) % inside.length].id) }

    // the menu leaves the frame see-through (it is briefly above the windows when it takes the keyboard)
    Rectangle { anchors.fill: parent; color: root.front ? "transparent" : Theme.paper; border.width: 1; border.color: Theme.ink }
    Rectangle {
        width: parent.width; height: root.headH
        color: Theme.ink
        Text {
            id: name
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.front ? Windows.nameOf(root.front.id) : Tr.t("No window")
            color: Theme.paper
            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true; font.letterSpacing: 1
        }
        Text {
            anchors.left: name.right; anchors.leftMargin: 16
            anchors.right: buttons.left; anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: root.front ? root.front.title : ""
            color: Theme.paperDark
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        component Mark: Rectangle {
            id: mark
            property string glyph
            property bool danger: false
            signal clicked()
            width: 26; height: 20
            color: hit.containsMouse ? (danger ? Theme.accent : Theme.paper) : "transparent"
            Text {
                anchors.centerIn: parent
                text: mark.glyph
                color: hit.containsMouse && !mark.danger ? Theme.ink : Theme.paper
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mark.clicked() }
        }
        Row {
            id: buttons
            anchors.right: parent.right; anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Mark { visible: root.inside.length > 1; glyph: "\uf053"; onClicked: root.step(-1) }
            Text {
                visible: root.inside.length > 1
                anchors.verticalCenter: parent.verticalCenter
                text: (root.index + 1) + "/" + root.inside.length
                color: Theme.paper
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
            }
            Mark { visible: root.inside.length > 1; glyph: "\uf054"; onClicked: root.step(1) }
            Mark { visible: root.front !== null; glyph: "\uf065"; onClicked: { var id = root.front.id; Windows.send("fullscreen", id, root.output); Windows.send("activate", id) } }
            Mark { visible: root.front !== null; glyph: "\uf2d1"; onClicked: Windows.send("minimize", root.front.id) }
            Mark { visible: root.front !== null; glyph: "\uf00d"; danger: true; onClicked: Windows.send("close", root.front.id) }
        }
    }
    Column {
        visible: root.front === null
        anchors.centerIn: parent
        spacing: 8
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Tr.t("NO SIGNAL")
            color: Theme.inkSoft
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 3; font.letterSpacing: 4
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Tr.t("Open an application, or pick a window in the Windows tab")
            color: Theme.inkSoft
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
    }
}
