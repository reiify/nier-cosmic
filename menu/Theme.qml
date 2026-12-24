pragma Singleton
import QtQuick

// NieR: Automata inspired: warm paper beige, dark olive-brown ink, thin lines.
QtObject {
    // palette
    readonly property color paper: "#cdc8b0"
    readonly property color panel: "#dad4bb"
    readonly property color paperDark: "#b4af9a"
    readonly property color ink: "#4e4b42"
    readonly property color inkSoft: "#6c695c"
    readonly property color accent: "#a4432b"


    // font
    readonly property string font: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 13
    readonly property int smallFontSize: 11
    readonly property int dateSize: 14
    readonly property int titleSize: 30

    // top bar
    readonly property int clockSize: 22
    readonly property int menuTop: 100
    readonly property int menuH: 28
    readonly property int menuGap: 18
    readonly property int ruleGap: 14
    readonly property int menuPad: 12
    readonly property int hoverMs: 160
    readonly property int iconBox: 20
    readonly property int tabInset: 40
    readonly property int bandH: 16

    // screen frame
    readonly property int frameMargin: 20
    readonly property int frameWidth: 1
    readonly property int markSize: 6
    readonly property int pad: 14
}
