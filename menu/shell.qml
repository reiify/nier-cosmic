import Quickshell
import Quickshell.Io
import QtQuick

// NieR menu and dock for COSMIC (start with nier-menu).
// Tabs, menu and search come from NierProjectLinux (MIT, see LICENSE-NierProjectLinux).
ShellRoot {
    id: shell

    // the menu: on every monitor, or on one
    Variants {
        model: Registry.all ? Quickshell.screens : []
        MenuScreen { required property var modelData; fixed: modelData; onQuitRequested: Qt.quit() }
    }
    LazyLoader {
        active: !Registry.all
        MenuScreen { onQuitRequested: Qt.quit() }
    }

    Variants {
        model: Registry.dock ? Quickshell.screens : []
        Dock { required property var modelData; screen: modelData }
    }
    LazyLoader {
        active: Registry.notify
        NoticeLayer {}
    }

    Binding { target: Windows; property: "active"; value: Session.shown || Registry.dock || Registry.notify }
    Component.onCompleted: if (Registry.pinned) Session.open()

    IpcHandler {
        target: "menu"
        function toggle(): void { if (!Session.shown) Session.open(); else if (Registry.pinned) Session.current().switchFocus(); else Session.hide() }
        function open(): void { Session.open() }
        function close(): void { if (Session.shown) Session.current().close() }
        // "Tab" or "Tab/Name"
        function go(key: string): void { Session.open(); Session.current().goTo(key) }
        function pin(on: string, screen: string): void { Session.current().setPinned(on === "on", screen) }
        function side(on: string): void { if (!Registry.pinned) Session.current().setSide(on === "on") }
        function all(on: string): void { Session.setAll(on === "on") }
        function dock(on: string): void { Registry.dock = on === "on"; Registry.save() }
        function notify(on: string): void { Registry.notify = on === "on"; Registry.save() }
        function clip(on: string): void { Registry.clip = on === "on"; Registry.save() }
        function lock(on: string): void { Registry.lock = on === "on" }
        function clips(): void { Session.current().showClips() }
        function tray(on: string): void { Tray.held = on !== "on" }
        function lang(code: string): void { Registry.lang = code === "system" ? "" : code; Registry.save() }
        function peek(): void { Session.peekDock() }
        function keyboard(output: string): void { Session.keyOutput = output }
        function window(action: string, id: string): void { Session.current().windowAction(action, id) }
        function state(): string { return Session.views.map(v => JSON.stringify(v.state())).join("\n") }
        function keys(): string { return Session.current().allKeys().join("\n") }
        function find(text: string): string { return Session.current().searchResults(text).map(r => r.kind + "\t" + (r.shown || r.name) + "\t" + r.loc).join("\n") }
    }
}
