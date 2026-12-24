import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// One plate of the dock, built like a tab of the menu: a tan plate with the sign on a dark square. Under the pointer
// or with the active window a dark plate rises from below and the square turns light. Small squares count the windows.
Item {
    id: root
    property string icon: ""              // icon name, or
    property string glyph: ""             // a sign of the font
    property int count: 0
    property bool active: false
    property bool asleep: false           // all its windows are minimized
    readonly property alias hovered: hit.containsMouse
    signal clicked()
    signal middleClicked()
    signal rightClicked()

    readonly property bool lit: hit.containsMouse || active
    implicitWidth: 42; implicitHeight: 42

    Rectangle { anchors.fill: parent; color: Theme.paperDark }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.lit ? parent.height : 0
        color: Theme.ink
        Behavior on height { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        anchors.centerIn: parent
        width: 34; height: 34
        color: root.lit ? Theme.panel : Theme.ink
        opacity: root.asleep && !root.lit ? 0.55 : 1
        Behavior on color { ColorAnimation { duration: Theme.hoverMs } }
    }
    IconImage {
        id: picture
        visible: false
        anchors.centerIn: parent
        implicitSize: 26
        source: root.icon === "" ? "" : root.icon.charAt(0) === "/" ? "file://" + root.icon : Quickshell.iconPath(root.icon, "application-x-executable")
        asynchronous: true
    }
    // the game keeps to one warm tone: every icon is brought into it
    MultiEffect {
        visible: root.icon !== ""
        anchors.fill: picture
        source: picture
        colorization: 1
        colorizationColor: "#efe2b6"        // grey values become shades of this
        contrast: 0.25
        brightness: root.lit ? -0.12 : 0.16
        opacity: root.asleep && !root.lit ? 0.6 : 1
    }
    Text {
        visible: root.glyph !== ""
        anchors.centerIn: parent
        text: root.glyph
        color: root.lit ? Theme.ink : Theme.paper
        font.family: Theme.font
        font.pixelSize: 20
        Behavior on color { ColorAnimation { duration: Theme.hoverMs } }
    }
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 3 }
        spacing: 3
        Repeater { model: Math.min(root.count, 4); Rectangle { width: 4; height: 4; color: Theme.ink } }
    }
    MouseArea {
        id: hit
        anchors.fill: parent
        anchors.margins: -3
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? root.rightClicked() : mouse.button === Qt.MiddleButton ? root.middleClicked() : root.clicked()
    }
}
