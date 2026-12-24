pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What the status line and the dock show, from scripts/status.py (it runs while one of them is on screen); the keyboard
// layout comes from COSMIC itself, through scripts/windows.py.
QtObject {
    id: root
    property var battery: null            // { level, plugged }
    property var net: null                // "wired", "wifi", "none"
    property var volume: null             // { level, muted }
    property var mic: []                  // programs that record
    property var camera: []               // programs that have a camera open
    readonly property bool busy: mic.length > 0 || camera.length > 0
    readonly property bool low: battery !== null && !battery.plugged && battery.level <= 15

    // ---- keyboard layout ----
    property var layouts: []              // ["us", "ru"], as in COSMIC's settings
    property var keyboard: FileView {
        path: Quickshell.env("HOME") + "/.config/cosmic/com.system76.CosmicComp/v1/xkb_config"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { var m = /\blayout:\s*"([^"]*)"/.exec(text()); root.layouts = m ? m[1].split(",").filter(l => l !== "") : [] }
    }
    // two letters; nothing to show with a single layout. The same letters twice (us, us dvorak) get a number
    readonly property var names: {
        var short = layouts.map(l => (({ us: "en", gb: "en", latam: "es", ua: "uk" })[l] || l).substring(0, 2).toUpperCase())
        return short.map((s, i) => short.filter(x => x === s).length > 1 ? s + (short.slice(0, i + 1).filter(x => x === s).length) : s)
    }
    readonly property string layout: layouts.length > 1 && Windows.layout >= 0 ? names[Windows.layout] || "" : ""
    function nextLayout() { Windows.send("layout", (Windows.layout + 1) % Math.max(1, layouts.length)) }

    // ---- signs of the font ----
    readonly property string netSign: net === "wired" ? "\u{f0200}" : net === "wifi" ? "\u{f05a9}" : "\u{f05aa}"
    readonly property string volumeSign: volume && !volume.muted && volume.level > 0 ? "\u{f057e}" : "\u{f075f}"
    readonly property string batterySign: !battery ? "" : battery.plugged ? "\u{f0084}" : low ? "\u{f0083}"
        : battery.level >= 95 ? "\u{f0079}" : String.fromCodePoint(0xf0079 + Math.max(1, Math.min(9, Math.round(battery.level / 10))))
    readonly property string micSign: "\u{f036c}"
    readonly property string cameraSign: "\u{f0567}"

    function changeVolume(up) { Quickshell.execDetached(Panes.host(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", up ? "2%+" : "2%-"])) }
    // the date as each language writes it
    function day(date) {
        return date.toLocaleDateString(Tr.locale, ({ en: "ddd, MMMM d", de: "ddd, d. MMMM", es: "ddd, d 'de' MMMM", fr: "ddd d MMMM", ja: "M月d日 (ddd)", ko: "M월 d일 (ddd)",
                                                     "zh-Hans": "M月d日 ddd", "zh-Hant": "M月d日 ddd" })[Tr.lang] || "ddd, d MMMM")
    }

    property bool wanted: Session.shown || Registry.dock
    property var proc: Process {
        running: root.wanted
        command: ["sh", Quickshell.shellPath("scripts/host.sh"), "python3", "-I", Quickshell.shellPath("scripts/status.py"), "watch"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                var d
                try { d = JSON.parse(line) } catch (e) { return }
                root.battery = d.battery; root.net = d.net; root.volume = d.volume
                if (JSON.stringify(d.mic) !== JSON.stringify(root.mic)) root.mic = d.mic
                if (JSON.stringify(d.camera) !== JSON.stringify(root.camera)) root.camera = d.camera
            }
        }
        onExited: if (root.wanted) again.start()
    }
    property var again: Timer { interval: 3000; onTriggered: root.proc.running = Qt.binding(() => root.wanted) }
}
