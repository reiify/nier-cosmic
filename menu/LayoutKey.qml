import QtQuick

// The keyboard layout in use, light letters on a dark key. Click: the next one.
Rectangle {
    id: root
    visible: Status.layout !== ""
    width: visible ? Math.max(28, label.implicitWidth + 12) : 0; height: 20
    color: hit.containsMouse ? Theme.accent : Theme.ink
    Behavior on color { ColorAnimation { duration: Theme.hoverMs } }
    Text {
        id: label
        anchors.centerIn: parent
        text: Status.layout
        color: Theme.paper
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true; font.letterSpacing: 1
    }
    MouseArea { id: hit; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Status.nextLayout() }
}
