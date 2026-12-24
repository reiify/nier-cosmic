import QtQuick

// The notifications that were not clicked away, newest first, in the menu's panel (Communication, Notifications).
// Click: open, like the card. The "-" takes one out.
Item {
    id: root
    property real room: 0                 // the height it may take
    signal opened()
    height: Math.min(col.height, room)
    readonly property bool watched: visible && Session.shown
    onWatchedChanged: if (watched) Notices.seen()
    Connections { target: Notices; enabled: root.watched; function onMissedChanged() { Qt.callLater(Notices.seen) } }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        Column {
            id: col
            width: flick.width
            Text {
                visible: Notices.list.length === 0
                x: 10
                height: 28
                verticalAlignment: Text.AlignVCenter
                text: Tr.row("NO NOTIFICATIONS")
                color: Theme.ink
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.letterSpacing: 1
            }
            Repeater {
                model: Notices.list
                Item {
                    id: line
                    required property var modelData
                    readonly property bool lit: hit.containsMouse || out.containsMouse
                    readonly property color fg: lit ? Theme.paper : Theme.ink
                    width: col.width
                    height: words.height + 17
                    Rectangle {
                        height: parent.height - 1
                        width: line.lit ? parent.width : 0
                        color: Theme.ink
                        Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.paperDark }
                    Rectangle { x: 10; y: 13; width: 7; height: 7; color: line.modelData.urgency >= 2 ? Theme.accent : line.fg }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.opened(); Notices.act(line.modelData.id, "") }
                    }
                    Column {
                        id: words
                        x: 26; y: 8
                        width: parent.width - x - 40
                        spacing: 3
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: line.modelData.time + "  " + Notices.appName(line.modelData)
                            color: line.lit ? Theme.paper : Theme.inkSoft
                            font.family: Theme.font; font.pixelSize: Theme.smallFontSize; font.letterSpacing: 1
                        }
                        Text {
                            visible: text !== ""
                            width: parent.width
                            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: line.modelData.title
                            color: line.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                        }
                        Text {
                            visible: text !== ""
                            width: parent.width
                            wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                            textFormat: Text.StyledText
                            text: line.modelData.body
                            color: line.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        }
                    }
                    Rectangle {
                        anchors { right: parent.right; rightMargin: 10 }
                        y: 8
                        width: 18; height: 18
                        color: out.containsMouse ? Theme.accent : "transparent"
                        border.width: 1; border.color: line.fg
                        Text { anchors.centerIn: parent; text: "\u2212"; color: line.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize }
                        MouseArea { id: out; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notices.dismiss(line.modelData.id) }
                    }
                }
            }
        }
    }
    NierScrollBar { view: flick; x: root.width + 4; height: flick.height }
}
