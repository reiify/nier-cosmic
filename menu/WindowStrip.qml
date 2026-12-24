import QtQuick

// Open windows as small plates in the bottom bar. The active one is dark, minimized ones are pale.
Flickable {
    id: root
    signal picked(string id)
    contentWidth: row.width
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentWidth > width
    Row {
        id: row
        height: parent.height
        spacing: 8
        Repeater {
            model: Windows.entries
            ChipButton {
                required property var modelData
                readonly property var win: Windows.get(modelData.id)
                text: modelData.name.length > 18 ? modelData.name.substring(0, 17) + "\u2026" : modelData.name
                selected: win !== null && win.activated
                opacity: win !== null && win.minimized ? 0.55 : 1
                onClicked: root.picked(modelData.id)
            }
        }
    }
}
