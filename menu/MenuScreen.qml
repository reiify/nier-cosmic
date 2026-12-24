import Quickshell
import Quickshell.Wayland
import QtQuick

// The menu on one monitor. Two ways to show it:
//   over everything : a full-screen layer above the windows, like the game's pause menu
//   with windows    : the menu lies under the windows and reserves the monitor's edges, so that maximized windows
//                     fill the frame on the right
Scope {
    id: view
    property var fixed: null              // the monitor, when every monitor has a menu; else COSMIC or Registry.screen picks
    property alias menu: menu
    signal quitRequested()

    readonly property bool side: menu.side
    readonly property bool framed: side && menu.shown
    readonly property var place: fixed ? fixed : side ? (Quickshell.screens.find(s => s.name === Registry.screen) || null) : null
    Component.onCompleted: Session.add(view)
    Component.onDestruction: Session.drop(view)

    PanelWindow {
        id: win
        visible: menu.opacity > 0
        screen: view.place
        // under the windows, but it comes up on the Top layer: COSMIC gives the keyboard only to a layer that appears there
        WlrLayershell.layer: !view.side ? WlrLayer.Overlay : sink.done && !grab.running ? WlrLayer.Bottom : WlrLayer.Top
        WlrLayershell.namespace: "nier-menu"
        WlrLayershell.keyboardFocus: !menu.shown ? WlrKeyboardFocus.None
            : view.side ? (grab.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            : view.fixed && Session.keyOutput !== "" && Session.keyOutput !== menu.output ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        Rectangle { width: parent.width; height: view.side ? probe.panelTop : parent.height; color: Theme.paper; opacity: menu.opacity }
        NierMenu {
            id: menu
            anchors.fill: parent
            anchors.topMargin: view.side ? probe.panelTop : 0      // the COSMIC panel stays visible above it
            output: win.screen ? win.screen.name : ""
            onQuitRequested: view.quitRequested()
            onKeyboardWanted: grab.restart()
        }
        HoverHandler { onHoveredChanged: if (hovered) Session.keyOutput = menu.output }
    }

    // Taking the keyboard back from a window: for a moment on the Top layer and exclusive. COSMIC looks for such a layer
    // only on the monitor in use, so an invisible one appears with it and brings COSMIC's attention to this monitor.
    // (Hiding and showing the menu itself would do too, but then Qt no longer notices when the keyboard leaves.)
    Timer { id: grab; interval: 200 }
    Connections {                         // menus on several monitors: the pointer came over to this one
        target: Session
        function onKeyOutputChanged() { if (view.fixed && menu.shown && !view.side && Session.keyOutput === menu.output && !menu.activeFocus) grab.restart() }
    }
    Helper {
        visible: grab.running && menu.shown
        WlrLayershell.layer: view.side ? WlrLayer.Top : WlrLayer.Overlay
        WlrLayershell.namespace: "nier-menu-attention"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        exclusiveZone: 0
        anchors { top: true; left: true }
    }

    // how much of the screen's top the COSMIC panel takes: what is left for a window minus what this menu reserves
    Helper {
        id: probe
        property real panelTop: 0
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "nier-menu-probe"
        exclusiveZone: 0
        anchors { top: true; bottom: true; left: true; right: true }
        function measure() {
            if (!screen || height <= 0 || width >= screen.width) return        // the edges are not reserved yet
            // without the panel what is missing is the COSMIC dock at the bottom
            panelTop = Registry.panel ? Math.max(0, screen.height - height - edges.top - edges.bottom) : 0
        }
        Connections { target: Registry; function onPanelChanged() { settle.restart() } }
        onHeightChanged: settle.restart()
        onWidthChanged: settle.restart()
        Timer { id: settle; interval: 60; onTriggered: probe.measure() }
    }
    QtObject {
        id: edges
        readonly property int top: Math.round(menu.frameY + menu.frameHead + 1)
        readonly property int bottom: Math.round(menu.height - menu.frameB + 1)
        readonly property int left: Math.round(menu.frameX + 1)
        readonly property int right: Math.round(menu.width - menu.frameR + 1)
    }
    component Helper: PanelWindow {
        visible: view.framed
        screen: view.place
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "nier-menu-edge"
        implicitWidth: 1; implicitHeight: 1
        color: "transparent"
        mask: Region {}
    }
    Helper { anchors { top: true; left: true; right: true } exclusiveZone: edges.top }
    Helper { anchors { bottom: true; left: true; right: true } exclusiveZone: edges.bottom }
    Helper { anchors { left: true; top: true; bottom: true } exclusiveZone: edges.left }
    Helper { anchors { right: true; top: true; bottom: true } exclusiveZone: edges.right }

    // COSMIC fits windows that are already maximized to newly reserved edges only when some layer goes away (cosmic-comp,
    // layer_destroyed), not when the edges appear. So an invisible one comes with the edges and leaves right after them.
    Helper { visible: view.framed && !late.done; anchors { top: true; left: true } exclusiveZone: 0 }
    Timer { id: late; property bool done: false; interval: 120; running: view.framed && !done; onTriggered: done = true }
    Timer { id: sink; property bool done: false; interval: 200; running: view.framed && !done; onTriggered: done = true }
    onFramedChanged: if (!framed) { late.done = false; sink.done = false }

    function state() {
        return { shown: menu.shown, pane: menu.pane, drill: menu.drill, rows: menu.rowCount, actions: menu.actionCount, side: view.side, pinned: menu.pinned, sunk: sink.done,
                 screen: menu.output, panel: probe.panelTop, focus: menu.activeFocus,
                 frame: [edges.left, probe.panelTop + edges.top, menu.width - edges.left - edges.right, menu.height - edges.top - edges.bottom] }
    }
}
