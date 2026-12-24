pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The state of the login screen and of the lock screen, the same on every monitor. The talk with greetd or PAM is in
// scripts/greet.py and scripts/lock.py; what is typed goes there and is not kept. If that fails, COSMIC's own screen takes over
// (see login/screen and lock.py).
QtObject {
    id: root
    readonly property bool lock: Quickshell.env("NIER_LOCK") === "1"       // which of the two this is
    readonly property date since: new Date()
    property var users: []                // [{ name, full, icon }]
    property var sessions: []
    property var last: ({})               // user -> session
    property string host: ""

    property int at: 0                    // the marked user; users.length: somebody who is not in the list
    readonly property bool other: at >= users.length
    readonly property var person: other ? null : users[at]
    property string name: ""              // who the talk is about
    property string session: ""

    // "wait": for greetd   "name": somebody else is typing a name   "ask": for the password or another answer   "ok"   "start"
    property string phase: "wait"
    property string question: ""          // what is asked for, as the system words it
    property bool secret: true
    property string typed: ""
    property string info: ""              // what the system has to say, a fingerprint reader for example
    property string error: ""
    property bool caps: false
    signal accepted()                     // the password was right: the screen shows it, then calls start()
    signal open()                         // take the lock away
    signal woke()                         // the computer slept: clocks are late

    function send(o) { proc.write(JSON.stringify(o) + "\n") }
    function pick(i) {
        if (phase === "ok" || phase === "start") return
        at = Math.max(0, Math.min(users.length, i))
        typed = ""; error = ""; info = ""
        name = ""
        if (other) { phase = "name"; send({ do: "begin", user: "" }) }
        else begin(person.name)
    }
    function begin(who) {
        phase = "wait"; name = who
        if (last[who] && sessions.indexOf(last[who]) >= 0) session = last[who]
        send({ do: "begin", user: who })
    }
    function answer() {
        if (phase === "name") { if (typed.trim() !== "") { var n = typed.trim(); typed = ""; error = ""; begin(n) } return }
        if (phase !== "ask") return
        var t = typed
        phase = "wait"; typed = ""; error = ""; info = ""
        send({ do: "answer", text: t })
    }
    function start() { if (phase === "ok") { phase = "start"; if (lock) open(); else send({ do: "start", session: session }) } }
    function nextSession() { if (sessions.length > 1) session = sessions[(sessions.indexOf(session) + 1) % sessions.length] }
    function power(what) { send({ do: "power", what: what }) }
    function toCosmic() { Qt.exit(3) }

    function accept(line) {
        var d
        try { d = JSON.parse(line) } catch (e) { return }
        if (d.users) {
            users = d.users; sessions = d.sessions; last = d.last; host = d.host
            session = sessions[0] || ""
            pick(Math.max(0, users.findIndex(u => u.name === d.user)))
        } else if (d.ask !== undefined) { question = d.ask.replace(/[:\s]+$/, ""); secret = d.secret; phase = "ask" }
        else if (d.info !== undefined) info = d.info
        else if (d.denied !== undefined) { phase = "wait"; error = Tr.t("Access denied") }
        else if (d.error !== undefined) { phase = "wait"; error = d.error }
        else if (d.ok) { phase = "ok"; accepted() }
        else if (d.started) Qt.exit(0)
        else if (d.layouts) Status.layouts = d.layouts
    }

    // tells login/screen or lock.py that this one works: the helper is there, a picture was drawn and, for the lock, the
    // compositor has closed the screen
    property bool drawn: false
    property bool covered: !lock
    readonly property bool working: drawn && covered && host !== ""
    onWorkingChanged: if (working) ready.setText("ready")
    property var ready: FileView { path: Quickshell.env("NIER_LOGIN_READY") || "/dev/null"; printErrors: false; atomicWrites: false }
    property var proc: Process {
        running: true
        command: ["python3", "-I"].concat(root.lock ? [Quickshell.shellPath("scripts/lock.py"), "pam"] : [Quickshell.shellPath("scripts/greet.py"), "serve"])
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.accept(line) }
        onExited: Qt.exit(4)
    }
}
