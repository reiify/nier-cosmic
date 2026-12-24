import Quickshell
import Quickshell.Wayland
import QtQuick

// The cards of new notifications, at the top right of the monitor in use, within what panels and the menu's frame leave
// free. Over the windows and over the open menu, but not over a full-screen window, as COSMIC does it too.
PanelWindow {
    id: layer
    visible: Notices.cards.count > 0
    screen: Quickshell.screens.find(s => s.name === Notices.output) || Quickshell.screens[0]
    WlrLayershell.layer: Session.shown && !Registry.side && !Registry.pinned ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "nier-notices"
    exclusiveZone: 0
    anchors { top: true; bottom: true; right: true }
    implicitWidth: 408
    color: "transparent"
    mask: Region { item: stack }

    Column {
        id: stack
        x: 8; y: 12
        width: parent.width - 28
        Repeater {
            model: Notices.cards
            NoticeCard { width: stack.width }
        }
    }
}
