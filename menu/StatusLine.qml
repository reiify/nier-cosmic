import QtQuick

// The state of the machine beside the clock: keyboard layout, network, volume, battery, how many programs
// are in the tray and, only while it is so, that one uses the microphone or a camera. Signs without plates, because plates are buttons here. Red is for what needs
// attention. A click opens the page of the menu about it; with little room the numbers go first, then network and volume.
Row {
    id: root
    property real room: 0
    property bool live: true              // the signs can be clicked; the login screen only shows them, and has the layout elsewhere
    readonly property int tray: live ? Tray.count : 0      // asked for elsewhere it would start a second tray
    signal go(string key)
    readonly property var signs: {
        var s = []
        if (Status.net !== null && !tight) s.push({ sign: Status.netSign, text: "", key: "Network/" + (Status.net === "wired" ? "Ethernet" : "Wi-Fi") })
        if (Status.volume !== null && !tight) s.push({ sign: Status.volumeSign, text: Status.volume.muted ? "" : String(Status.volume.level), key: "System/Audio", wheel: true })
        if (Status.battery !== null) s.push({ sign: Status.batterySign, text: Status.battery.plugged ? "" : Status.battery.level + "%", key: "System/Battery Status", red: Status.low, keep: Status.low })
        if (tray > 0 && !tight) s.push({ sign: "\u{f003b}", text: String(tray), key: Tray.page, red: Tray.alert })
        if (Status.mic.length > 0) s.push({ sign: Status.micSign, text: "", key: "System/Microphone", red: true })
        if (Status.camera.length > 0) s.push({ sign: Status.cameraSign, text: "", key: "System/Microphone", red: true })
        return s
    }
    readonly property bool keyed: live && Status.layout !== ""
    readonly property int plain: (keyed ? 57 : 0) + 34 * ((Status.net !== null ? 1 : 0) + (Status.volume !== null ? 1 : 0) + (Status.battery !== null ? 1 : 0) + (tray > 0 ? 1 : 0)
                                                                         + (Status.mic.length > 0 ? 1 : 0) + (Status.camera.length > 0 ? 1 : 0))
    readonly property bool brief: room < plain + 65 + (tray > 0 ? 14 : 0)
    readonly property bool tight: room < plain
    visible: room >= 90
    spacing: 13
    height: 28

    LayoutKey { visible: root.keyed; anchors.verticalCenter: parent.verticalCenter }
    Rectangle { visible: root.keyed && root.signs.length > 0; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Theme.inkSoft; opacity: 0.6 }
    Repeater {
        model: root.signs
        Item {
            id: it
            required property var modelData
            readonly property color ink: modelData.red ? Theme.accent : Theme.ink
            width: sign.implicitWidth + (words.visible ? words.implicitWidth + 5 : 0); height: 28
            Text {
                id: sign
                anchors.verticalCenter: parent.verticalCenter
                text: it.modelData.sign
                color: it.ink
                font.family: Theme.font; font.pixelSize: 19
            }
            Text {
                id: words
                visible: text !== "" && (!root.brief || it.modelData.keep === true)
                x: sign.implicitWidth + 5
                anchors.verticalCenter: parent.verticalCenter
                text: it.modelData.text
                color: it.ink
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            // the line that comes in under what can be clicked
            Rectangle {
                anchors.bottom: parent.bottom
                height: 2; width: hit.containsMouse ? parent.width : 0
                color: it.ink
                Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                id: hit
                anchors.fill: parent
                enabled: root.live
                anchors.leftMargin: -5; anchors.rightMargin: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go(it.modelData.key)
                property real turned: 0      // a touchpad sends many small turns
                onWheel: wheel => {
                    if (!it.modelData.wheel) return
                    turned += wheel.angleDelta.y
                    if (Math.abs(turned) >= 60) { Status.changeVolume(turned > 0); turned = 0 }
                }
            }
        }
    }
}
