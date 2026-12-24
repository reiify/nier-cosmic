//@ pragma ShellId nier-lock
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

// The lock screen, in place of cosmic-greeter's. Started by scripts/lock.py for each lock; it ends with 0 when it was unlocked,
// and with anything else COSMIC's own takes over. The compositor keeps the screen closed until `locked` is taken back here.
ShellRoot {
    id: shell
    property bool opening: false
    function open() { if (!opening) { opening = true; lock.locked = false; gone.start() } }
    Component.onCompleted: { Quickshell.watchFiles = false; lock.locked = true }      // an update of the files must not touch a closed screen

    Binding { target: Windows; property: "active"; value: true }       // tells which keyboard layout is on
    Binding { target: Status; property: "wanted"; value: true }

    WlSessionLock {
        id: lock
        onSecureChanged: if (secure) Login.covered = true
        onLockedChanged: if (!locked && !shell.opening) Qt.exit(5)      // somebody else has the lock
        WlSessionLockSurface {
            color: Theme.paper
            LoginScreen { anchors.fill: parent }
        }
    }
    Connections { target: Login; function onOpen() { shell.open() } }
    Timer { id: gone; interval: 200; onTriggered: Qt.exit(0) }          // the compositor has heard of it by then

    IpcHandler {
        target: "lock"
        function open(): void { shell.open() }                          // logind says so: loginctl unlock-session
        function awake(): void { Login.woke() }
    }
}
