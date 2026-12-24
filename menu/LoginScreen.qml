import Quickshell
import QtQuick
import QtQuick.Effects

// The login screen on one monitor, laid out like the game's screen for loading a record: the users as a list on the left, the
// marked one on the right with the field for the password, the keys at the bottom. The lock screen is the same with only the user
// who locked it and a large clock in place of the list (Login.lock).
// Keyboard: up / down users, Enter, Esc empties the field (then back to the name), F2 next session, F8 COSMIC's own screen.
FocusScope {
    id: root
    focus: true
    readonly property bool narrow: width < 1500
    readonly property bool low: height < 870
    readonly property int inset: narrow ? 24 : Theme.tabInset
    readonly property int headY: low ? 76 : Theme.menuTop
    readonly property bool busy: Login.phase === "wait"
    readonly property bool done: Login.phase === "ok" || Login.phase === "start"
    readonly property var names: Login.users.map(u => u.full).concat(Login.lock ? [] : [Tr.t("Other User")])
    readonly property string title: Login.lock ? "Locked" : "Login"

    Component.onCompleted: field.forceActiveFocus()
    Connections { target: Login.drawn ? null : root.Window.window; function onFrameSwapped() { Login.drawn = true } }

    component Words: Text {
        color: Theme.ink
        textFormat: Text.PlainText
        font.family: Theme.font; font.pixelSize: Theme.fontSize
    }

    // ---- ground and frame, as in the menu ----
    Image { anchors.fill: parent; source: Qt.resolvedUrl("ground.png"); fillMode: Image.PreserveAspectCrop }
    MouseArea { anchors.fill: parent; onPressed: field.forceActiveFocus() }
    Rectangle { anchors.fill: parent; anchors.margins: Theme.frameMargin; color: "transparent"; border.width: Theme.frameWidth; border.color: Theme.ink }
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

    // ---- top: the machine, the clock, the switches ----
    Row {
        x: Theme.frameMargin + root.inset; y: Theme.frameMargin + Theme.pad
        height: 28; spacing: 12
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; color: Theme.ink }
        Words { anchors.verticalCenter: parent.verticalCenter; text: Login.host; font.bold: true; font.letterSpacing: 2 }
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Connections { target: Login; function onWoke() { clock.enabled = false; clock.enabled = true } }
    Column {
        visible: !Login.lock
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.frameMargin + Theme.pad - (root.low ? 3 : 0)
        spacing: 4
        Words { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "HH:mm"); font.pixelSize: Theme.clockSize; font.letterSpacing: 4 }
        Words { visible: !root.low; anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.date, "yyyy.MM.dd"); color: Theme.inkSoft; font.pixelSize: Theme.dateSize; font.letterSpacing: 3 }
    }
    Row {
        id: chips
        anchors.right: parent.right; anchors.rightMargin: Theme.frameMargin + root.inset
        y: Theme.frameMargin + Theme.pad
        spacing: 10
        // what ends the machine's work wants a second click
        component Power: ChipButton {
            property string label
            property string what
            property bool sure: false
            text: sure ? Tr.t("Confirm") : label
            selected: sure
            onClicked: { if (sure || what === "suspend") { sure = false; Login.power(what) } else sure = true; field.forceActiveFocus() }
            Timer { interval: 4000; running: parent.sure; onTriggered: parent.sure = false }
        }
        Power { label: Tr.t("Suspend"); what: "suspend" }
        Power { visible: !Login.lock; label: Tr.t("Restart"); what: "reboot" }
        Power { visible: !Login.lock; label: Tr.t("Shut Down"); what: "poweroff" }
    }
    StatusLine {
        live: false
        room: chips.x - 24 - root.width / 2 - 85
        anchors.right: chips.left; anchors.rightMargin: 24
        y: Theme.frameMargin + Theme.pad
    }
    Rectangle { x: Theme.frameMargin; y: root.headY; width: parent.width - 2 * x; height: 2; color: Theme.ink }
    Image { x: Theme.frameMargin; y: root.headY + 2; width: parent.width - 2 * x; height: Theme.bandH; source: Qt.resolvedUrl("band.png"); fillMode: Image.Tile }

    // ---- the record ----
    Item {
        id: desk
        width: list.width + 32 + card.width
        height: card.y + card.height
        x: Math.round((root.width - width) / 2)
        y: Math.round(Math.max(root.headY + 40, root.headY + (root.height - root.headY - 90 - height) * 0.38))

        Item {
            id: title
            width: name.width + 3; height: name.height + 3
            Words { x: 3; y: 3; text: name.text; color: Theme.paperDark; font: name.font }
            Words { id: name; text: Tr.tab(root.title).toUpperCase(); font.pixelSize: Theme.titleSize; font.letterSpacing: 3 }
        }
        Words { visible: text !== "- "; x: title.width + 12; y: name.baselineOffset - baselineOffset; text: "- " + Tr.beside(root.title); font.pixelSize: Theme.fontSize + 3 }
        Words { id: sub; y: title.height + 6; text: Login.lock ? Tr.t("SESSION ON HOLD / IDENTITY CHECK") : Tr.t("IDENTITY CHECK / PERSONAL RECORD"); color: Theme.inkSoft; font.letterSpacing: 2 }

        // the lock screen: what one looks at it for most
        Item {
            visible: Login.lock
            y: list.y; width: list.width; height: card.height
            Rectangle { width: 6; height: parent.height; color: Theme.paperDark }
            Words { x: 27; y: -7; text: time.text; color: Theme.paperDark; font: time.font }
            Words { id: time; x: 23; y: -11; text: Qt.formatDateTime(clock.date, "HH:mm"); font.pixelSize: 72; font.letterSpacing: 2 }
            Rectangle { x: 26; y: 90; width: 226; height: 2; color: Theme.ink }
            Words { x: 26; y: 104; width: 240; wrapMode: Text.Wrap; text: Status.day(clock.date); font.pixelSize: Theme.dateSize; font.letterSpacing: 1 }
        }
        // the users
        ListView {
            id: list
            visible: !Login.lock
            y: sub.y + sub.height + 32
            width: 266; height: Math.min(contentHeight, Math.max(card.height, 240))
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            spacing: 12
            model: root.names
            currentIndex: Login.at
            highlightMoveDuration: Theme.hoverMs
            Rectangle { z: -1; width: 6; height: parent.height; color: Theme.paperDark }
            delegate: Item {
                id: row
                required property string modelData
                required property int index
                readonly property bool lit: Login.at === index || hit.containsMouse
                width: 266; height: 32
                Words { visible: Login.at === row.index; x: -2; anchors.verticalCenter: parent.verticalCenter; text: "\u25c2"; font.pixelSize: Theme.fontSize + 2 }
                Item {
                    x: 26; width: 240; height: parent.height
                    Rectangle { anchors.fill: parent; color: Theme.paperDark }
                    Rectangle {
                        height: parent.height; width: row.lit ? parent.width : 0
                        color: Theme.ink
                        Behavior on width { NumberAnimation { duration: Theme.hoverMs; easing.type: Easing.OutCubic } }
                    }
                    Rectangle { x: 11; anchors.verticalCenter: parent.verticalCenter; width: 11; height: 11; color: row.lit ? Theme.paper : Theme.ink }
                    Words { x: 32; width: 200; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: row.modelData; color: row.lit ? Theme.paper : Theme.ink; font.pixelSize: Theme.fontSize + 1; font.letterSpacing: 1 }
                }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (Login.at !== row.index) Login.pick(row.index); field.forceActiveFocus() }
                }
            }
        }

        // the marked one
        Rectangle { x: card.x + 4; y: card.y + 4; width: card.width; height: card.height; color: Theme.inkSoft; opacity: 0.55 }
        Rectangle {
            id: card
            x: list.width + 32; y: list.y
            width: root.narrow ? 520 : 600; height: inner.y + inner.height + 16
            color: Theme.panel

            Rectangle {
                id: head
                width: parent.width; height: 30
                color: Theme.ink
                Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; color: Theme.paper }
                Words { x: 28; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: root.names[Login.at] || ""; color: Theme.paper; font.bold: true; font.letterSpacing: 1 }
            }

            Column {
                id: inner
                x: 16; y: head.height + 16
                width: parent.width - 32
                spacing: 16

                Row {
                    width: parent.width; spacing: 16
                    // the picture on a dark square, in the one warm tone of all icons
                    Rectangle {
                        width: 96; height: 96
                        color: Theme.ink
                        Image {
                            id: face
                            visible: false
                            anchors.fill: parent; anchors.margins: 3
                            source: Login.person && Login.person.icon !== "" ? "file://" + encodeURI(Login.person.icon) : ""
                            sourceSize { width: 192; height: 192 }
                            fillMode: Image.PreserveAspectCrop
                        }
                        MultiEffect { visible: face.status === Image.Ready; anchors.fill: face; source: face; colorization: 1; colorizationColor: "#efe2b6"; contrast: 0.15; brightness: 0.08 }
                        Words { visible: face.status !== Image.Ready; anchors.centerIn: parent; text: "\uf007"; color: Theme.paper; font.pixelSize: 40 }
                    }
                    Column {
                        width: parent.width - 112
                        component Line: Item {
                            property alias key: k.text
                            property alias value: v.text
                            width: parent.width; height: 32
                            Words { id: k; anchors.verticalCenter: parent.verticalCenter; font.letterSpacing: 1 }
                            Words { id: v; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: parent.width - k.width - 16; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight }
                            Rectangle { y: 31; width: parent.width; height: 1; color: Theme.paperDark }
                        }
                        Line { key: Tr.t("USER"); value: Login.name || "\u2014" }
                        Line {
                            key: Login.lock ? Tr.t("LOCKED SINCE") : Tr.t("SESSION"); value: Login.lock ? Qt.formatDateTime(Login.since, "HH:mm") : Login.session + (Login.sessions.length > 1 ? "  \uf054" : "")
                            MouseArea { anchors.fill: parent; enabled: Login.sessions.length > 1; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: { Login.nextSession(); field.forceActiveFocus() } }
                        }
                        Line { key: Tr.t("STATE"); value: root.done ? Tr.t("confirmed") : root.busy ? Tr.t("checking") : Tr.t("locked") }
                    }
                }

                // the password, and in its place the bar that fills when it was right
                Column {
                    width: parent.width; spacing: 7
                    Words {
                        width: parent.width; height: 20; verticalAlignment: Text.AlignVCenter
                        LayoutKey { anchors.right: parent.right }        // here, where a wrong one would matter
                        text: root.done ? Tr.t("LOADING") : Login.phase === "name" ? Tr.t("USER NAME") : Login.secret && /^(password|)$/i.test(Login.question) ? Tr.t("PASSWORD") : Login.question
                        color: Theme.inkSoft; font.pixelSize: Theme.smallFontSize + 1; font.letterSpacing: 2
                    }
                    Rectangle {
                        width: parent.width; height: 38
                        color: Theme.paperDark
                        border.width: 1; border.color: Login.error !== "" ? Theme.accent : Theme.ink

                        Rectangle { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; visible: !root.done; color: Login.error !== "" ? Theme.accent : Theme.ink }
                        TextInput {
                            id: field
                            x: 38
                            width: parent.width - x - (eye.visible ? 48 : 14)
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !root.done
                            focus: true
                            clip: true
                            readOnly: root.busy || root.done
                            property bool bare: false          // show what is typed
                            readonly property bool masked: Login.phase !== "name" && Login.secret && !bare
                            echoMode: masked ? TextInput.Password : TextInput.Normal
                            passwordCharacter: "\u25a0"; passwordMaskDelay: 0
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                            maximumLength: 1024
                            color: Theme.ink; selectionColor: Theme.ink; selectedTextColor: Theme.paper
                            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.letterSpacing: masked ? 4 : 1
                            cursorDelegate: Rectangle {
                                visible: field.activeFocus && !field.readOnly
                                width: 8; color: Theme.ink
                                SequentialAnimation on opacity { running: true; loops: Animation.Infinite; PropertyAction { value: 0.85 } PauseAnimation { duration: 550 } PropertyAction { value: 0 } PauseAnimation { duration: 450 } }
                            }
                            // the same text on every monitor
                            onTextEdited: { Login.typed = text; Login.error = "" }
                            Connections { target: Login; function onTypedChanged() { if (field.text !== Login.typed) field.text = Login.typed } }
                            Connections { target: Login; function onAtChanged() { field.bare = false } }
                            onAccepted: Login.answer()
                            Keys.onPressed: event => {
                                // no toolkit tells about Caps Lock here, but a letter does
                                if (event.key === Qt.Key_CapsLock) Login.caps = false
                                else if (event.text.length === 1 && event.text.toLowerCase() !== event.text.toUpperCase())
                                    Login.caps = (event.text === event.text.toUpperCase()) !== ((event.modifiers & Qt.ShiftModifier) !== 0)
                                event.accepted = true
                                if (event.key === Qt.Key_Up) { if (!Login.lock) Login.pick(Login.at - 1) }
                                else if (event.key === Qt.Key_Down) { if (!Login.lock && !Login.other) Login.pick(Login.at + 1) }
                                else if (event.key === Qt.Key_Escape) { if (Login.other && Login.typed === "") Login.pick(Login.at); else { Login.typed = ""; Login.error = "" } }
                                else if (event.key === Qt.Key_F2) Login.nextSession()
                                else if (event.key === Qt.Key_F8) Login.toCosmic()
                                else event.accepted = false
                            }
                        }
                        Words {
                            id: eye
                            visible: !root.done && Login.phase !== "name" && Login.secret && Login.typed !== ""
                            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                            text: field.bare ? "\uf070" : "\uf06e"
                            color: look.containsMouse ? Theme.accent : Theme.ink; font.pixelSize: Theme.fontSize + 3
                            MouseArea { id: look; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { field.bare = !field.bare; field.forceActiveFocus() } }
                        }
                        Rectangle {
                            id: bar
                            property real part: 0
                            visible: root.done
                            x: 5; y: 5; height: parent.height - 10; width: (parent.width - 10) * part
                            color: Theme.ink
                        }
                        // a check that takes a while: a mark runs along the lower edge
                        Rectangle {
                            visible: root.busy && Login.typed === ""
                            y: parent.height - 3; width: 60; height: 3; color: Theme.ink
                            SequentialAnimation on x { running: root.busy; loops: Animation.Infinite; NumberAnimation { from: 0; to: card.width - 92; duration: 900; easing.type: Easing.InOutQuad } NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutQuad } }
                        }
                    }
                    Words {
                        width: parent.width; height: 34
                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                        text: Login.error !== "" ? Login.error + (Login.info !== "" ? ". " + Login.info : "") : Login.info !== "" ? Login.info : Login.caps && !root.done ? Tr.t("Caps Lock is on") : ""
                        color: Login.error !== "" || Login.info === "" ? Theme.accent : Theme.ink
                    }
                }

                ChipButton {
                    width: parent.width
                    text: Login.phase === "name" ? Tr.t("Next") : Login.lock ? Tr.t("Unlock") : Tr.t("Log In")
                    enabledLook: Login.phase === "ask" || Login.phase === "name"
                    onClicked: { Login.answer(); field.forceActiveFocus() }
                }
            }
        }
    }

    // ---- bottom: what is going on, and the keys ----
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                  leftMargin: Theme.frameMargin; rightMargin: Theme.frameMargin; bottomMargin: Theme.frameMargin + 14 }
        height: 56
        Rectangle { width: parent.width; height: 2; color: Theme.ink }
        Rectangle { x: root.inset; y: 20; width: 10; height: 10; color: Theme.ink }
        Words { x: root.inset + 24; y: 14; text: root.names[Login.at] || ""; font.pixelSize: Theme.fontSize + 1; font.bold: true; font.letterSpacing: 1 }
        Words {
            x: root.inset + 24; y: 34
            text: Login.lock ? root.done ? Tr.t("The session goes on") : Tr.t("Enter the password to unlock") : root.done ? Tr.t("The session is starting") : Login.phase === "name" ? Tr.t("Enter the name of the user") : Tr.t("Enter the password to log in")
            color: Theme.inkSoft
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: root.inset
            y: 22
            spacing: 22
            Repeater {
                model: Login.lock ? [["ENTER", "UNLOCK"], ["ESC", "CLEAR"], ["F8", "COSMIC LOCK SCREEN"]] : [["↑↓", "USER"]].concat(Login.sessions.length > 1 ? [["F2", "SESSION"]] : []).concat([["ENTER", "LOG IN"], ["ESC", "CLEAR"], ["F8", "COSMIC LOGIN SCREEN"]])
                Row {
                    id: hint
                    required property var modelData
                    spacing: 7
                    Rectangle {
                        width: hk.implicitWidth + 10; height: 18
                        color: Theme.ink
                        Words { id: hk; anchors.centerIn: parent; text: hint.modelData[0]; color: Theme.paper; font.pixelSize: Theme.smallFontSize }
                    }
                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Tr.t(hint.modelData[1]); font.pixelSize: Theme.smallFontSize; font.letterSpacing: 1; font.underline: f8.containsMouse
                        MouseArea { id: f8; anchors.fill: parent; anchors.margins: -6; enabled: hint.modelData[0] === "F8"; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: Login.toCosmic() }
                    }
                }
            }
        }
    }

    // ---- coming and going: paper over everything that lifts, and comes back when the session starts (a lock is just gone) ----
    Rectangle { id: veil; anchors.fill: parent; color: Theme.paper; NumberAnimation on opacity { from: 1; to: 0; duration: 350; easing.type: Easing.OutCubic } }
    SequentialAnimation {
        id: enter
        NumberAnimation { target: bar; property: "part"; from: 0; to: 1; duration: Login.lock ? 220 : 420; easing.type: Easing.InOutQuad }
        NumberAnimation { target: veil; property: "opacity"; to: Login.lock ? 0 : 1; duration: Login.lock ? 0 : 180 }
        ScriptAction { script: Login.start() }             // the first monitor that is through; the others find it done
    }
    Connections {
        target: Login
        function onAccepted() { enter.start() }
        function onPhaseChanged() { if (!root.done && enter.running === false && veil.opacity === 1 && Login.phase !== "wait") veil.opacity = 0 }
    }
}
