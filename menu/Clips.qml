pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What was copied, from scripts/clipboard.py (it runs while Registry.clip is on). In memory only.
// The page Archive, Clipboard shows it as buttons, the newest first; Super+V opens it there.
QtObject {
    id: root
    readonly property string page: "Archive/Clipboard"
    property var list: []                 // [{ id, text, image, size, files, time }]
    property bool able: true              // false: this version of COSMIC keeps the clipboard to itself
    signal picked()                       // something is in the clipboard now: back to the window

    readonly property var rows: !able ? [["NOT AVAILABLE", "", -1, ""]] : list.length === 0 ? [["NOTHING COPIED YET", "", -1, ""]] : []
    readonly property var actions: list.map(c => ({ label: c.image !== "" ? Tr.t("Picture") + "  " + c.size[0] + " \u00d7 " + c.size[1] : c.text, raw: true, thumb: c.image,
                                                    call: () => pick(c.id), cut: () => send({ do: "drop", id: c.id }) }))
        .concat(list.length > 0 ? [{ label: "Clear All", call: () => send({ do: "clear" }) }] : [])
        .concat([{ label: "Turn Off the History", cmd: [Quickshell.shellPath("nier-menu"), "clip", "off"] }])

    function send(o) { if (proc.running) proc.write(JSON.stringify(o) + "\n") }
    function pick(id) { send({ do: "pick", id: id }); picked() }

    property var proc: Process {
        running: Registry.clip
        command: ["sh", Quickshell.shellPath("scripts/host.sh"), "python3", "-I", Quickshell.shellPath("scripts/clipboard.py"), "watch"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                var d
                try { d = JSON.parse(line) } catch (e) { return }
                if (d.clips) root.list = d.clips
                if (d.able !== undefined) root.able = d.able
            }
        }
        onExited: { root.list = []; root.able = true; if (Registry.clip) again.start() }
    }
    property var again: Timer { interval: 1500; onTriggered: root.proc.running = Qt.binding(() => Registry.clip) }
}
