pragma Singleton
import Quickshell
import QtQuick

// What all menu screens share: whether the menu is up, and which screen has the keyboard.
QtObject {
    id: root
    property bool shown: false
    property var views: []                // the MenuScreen of every monitor that has one
    property string keyOutput: ""         // monitor whose menu takes the keyboard (the one under the pointer)

    function add(v) { views = views.concat([v]) }
    function drop(v) { views = views.filter(x => x !== v) }
    function lastOutput() { var w = Windows.get(Windows.lastActive); return w ? w.output : "" }
    // the menu to talk to: the one with the keyboard, else the one on the monitor that was used last
    function current() {
        var v = views.find(x => x.menu.activeFocus) || views.find(x => x.menu.output === lastOutput()) || views[0]
        return v ? v.menu : null
    }
    function open() { if (!shown) keyOutput = lastOutput(); shown = true }
    function hide() { shown = false }
    // is there a menu on this monitor right now (the dock makes room for it)
    function covers(output) { return shown && views.some(v => v.menu.output === output) }

    // the dock comes out over the windows for a few seconds (nier-menu dock show)
    readonly property alias peeking: peek.running
    function peekDock() { peek.restart() }
    property var timer: Timer { id: peek; interval: 4000 }

    // rebuilding the screens from a button on one of them: after its click is done
    function setAll(on) { Qt.callLater(function () { Registry.all = on; Registry.save() }) }
}
