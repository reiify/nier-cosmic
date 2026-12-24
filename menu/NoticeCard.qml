import QtQuick
import QtQuick.Effects

// One notification, built like the game's message windows: a dark title bar that wipes in, a light plate that opens under
// it, an offset line behind. The thin line under the title is the time it stays; it waits while the pointer is on the card.
// Click: open. Right click or the cross: away with it. Red is only for what is urgent.
Item {
    id: root
    required property int nid
    required property bool going
    // a card that is leaving keeps showing what it had
    property var n: null
    readonly property var now: Notices.get(nid)
    onNowChanged: take()
    Component.onCompleted: take()
    function take() { if (now && now !== n) { var again = n !== null; n = now; if (again && left.running) left.restart() } }

    readonly property bool urgent: n !== null && n.urgency >= 2
    readonly property var buttons: n ? n.actions.filter(a => a[0] !== "default" && a[1] !== "") : []
    readonly property string pic: n ? Notices.source(n) : ""
    readonly property int full: head.height + 4 + Math.max(words.height, pic !== "" ? 48 : 0) + 24 + (buttons.length > 0 ? acts.height + 12 : 0)
    property real wipe: 0                 // the title bar, 0..1
    property real unfold: 0               // the plate under it, 0..1
    property real room: 0                 // the place in the stack, 0..1

    height: (full + 16) * room
    opacity: 1

    SequentialAnimation {
        running: true
        ParallelAnimation {
            NumberAnimation { target: root; property: "room"; to: 1; duration: 140; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "wipe"; to: 1; duration: 200; easing.type: Easing.OutCubic }
        }
        NumberAnimation { target: root; property: "unfold"; to: 1; duration: 160; easing.type: Easing.OutCubic }
    }
    onGoingChanged: if (going) leave.start()
    SequentialAnimation {
        id: leave
        NumberAnimation { target: root; property: "unfold"; to: 0; duration: 120; easing.type: Easing.InCubic }
        ParallelAnimation {
            NumberAnimation { target: root; property: "wipe"; to: 0; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "room"; to: 0; duration: 130; easing.type: Easing.InCubic }
        }
        ScriptAction { script: Notices.gone(root.nid) }
    }

    HoverHandler { id: over }
    NumberAnimation {
        id: left
        target: rest; property: "part"
        from: 1; to: 0
        duration: root.n ? Math.max(1, Notices.stay(root.n)) : 1
        running: root.n !== null && Notices.stay(root.n) > 0
        paused: running && over.hovered
        onFinished: if (!root.going) Notices.expire(root.nid)
    }

    Rectangle { x: 4; y: 4; width: parent.width * root.wipe; height: plate.y + plate.height; color: Theme.inkSoft; opacity: 0.55 }

    Rectangle {
        id: plate
        y: 0
        width: parent.width * root.wipe
        height: head.height + (root.full - head.height) * root.unfold
        color: Theme.panel
        clip: true

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => mouse.button === Qt.RightButton ? Notices.dismiss(root.nid) : Notices.act(root.nid, "")
        }

        Rectangle {
            id: head
            width: parent.width; height: 26
            color: root.urgent ? Theme.accent : Theme.ink
            Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; color: Theme.paper }
            Text {
                x: 25
                width: root.width - x - time.width - 44
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.n ? Notices.appName(root.n) : ""
                color: Theme.paper
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true; font.letterSpacing: 1
            }
            Text {
                id: time
                x: root.width - width - 34
                anchors.verticalCenter: parent.verticalCenter
                text: root.n ? root.n.time : ""
                color: Theme.paper
                font.family: Theme.font; font.pixelSize: Theme.smallFontSize; font.letterSpacing: 1
            }
            Rectangle {
                x: root.width - 26
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18
                color: cross.containsMouse ? Theme.paper : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: "\u00d7"
                    color: cross.containsMouse ? head.color : Theme.paper
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 3
                }
                MouseArea { id: cross; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notices.dismiss(root.nid) }
            }
        }
        Rectangle {
            id: rest
            property real part: 1
            visible: left.running
            y: head.height + 2
            width: root.width * part; height: 2
            color: Theme.ink
            opacity: 0.7
        }

        // the picture on a dark square, in the one warm tone of all icons
        Rectangle {
            id: frame
            visible: root.pic !== ""
            x: 12; y: head.height + 16
            width: 48; height: 48
            color: Theme.ink
            Image {
                id: picture
                visible: false
                anchors.fill: parent
                anchors.margins: root.n && root.n.image.charAt(0) === "/" ? 2 : 6
                source: root.pic
                sourceSize { width: 96; height: 96 }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            MultiEffect { anchors.fill: picture; source: picture; colorization: 1; colorizationColor: "#efe2b6"; contrast: 0.25; brightness: 0.16 }
        }

        Column {
            id: words
            x: root.pic !== "" ? 72 : 14; y: head.height + 14
            width: root.width - x - 14
            spacing: 4
            Text {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.n ? root.n.title : ""
                color: root.urgent ? Theme.accent : Theme.ink
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
            Text {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight
                textFormat: Text.StyledText       // notify.py leaves only bold, italic, underline and line breaks in it
                text: root.n ? root.n.body : ""
                color: Theme.ink
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                lineHeight: 1.1
            }
            Rectangle {                           // how far something is, when the program says so
                visible: root.n !== null && root.n.value >= 0
                width: parent.width; height: 8
                color: Theme.paperDark
                Rectangle { height: parent.height; width: root.n ? parent.width * Math.max(0, Math.min(100, root.n.value)) / 100 : 0; color: Theme.ink }
            }
        }
        Flow {
            id: acts
            visible: root.buttons.length > 0
            x: 12; y: root.full - height - 12
            width: root.width - 24
            spacing: 8
            Repeater {
                model: root.buttons
                ChipButton {
                    required property var modelData
                    text: modelData[1]
                    width: Math.min(implicitWidth, acts.width)
                    clip: true
                    onClicked: Notices.act(root.nid, modelData[0])
                }
            }
        }
    }
}
