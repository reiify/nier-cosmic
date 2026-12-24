//@ pragma ShellId nier-login
import Quickshell
import Quickshell.Wayland
import QtQuick

// The login screen, in place of cosmic-greeter's. Started by login/screen inside COSMIC's compositor, before anybody is
// logged in and as the user cosmic-greeter. The same on every monitor: wherever the keyboard is, it types into the same field.
ShellRoot {
    Binding { target: Windows; property: "active"; value: true }       // tells which keyboard layout is on
    Binding { target: Status; property: "wanted"; value: true }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nier-login"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: Theme.paper
            LoginScreen { anchors.fill: parent }
        }
    }
}
